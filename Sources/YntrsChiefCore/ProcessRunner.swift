import Darwin
import Foundation

public struct ProcessResult: Sendable {
    public var exitCode: Int32
    public var stdout: String
    public var stderr: String

    public init(exitCode: Int32, stdout: String, stderr: String) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }
}

public enum ProcessRunnerError: LocalizedError, Equatable {
    case timedOut
    case cancelled
    case launchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .timedOut: return "The command timed out."
        case .cancelled: return "The command was cancelled."
        case .launchFailed(let message): return message
        }
    }
}

public enum ProcessRunner {
    public static func run(
        executable: String,
        arguments: [String],
        currentDirectory: String? = nil,
        extraEnvironment: [String: String] = [:],
        timeout: TimeInterval
    ) async throws -> ProcessResult {
        let control = RunControl()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        let result = try runSync(
                            executable: executable,
                            arguments: arguments,
                            currentDirectory: currentDirectory,
                            extraEnvironment: extraEnvironment,
                            timeout: timeout,
                            control: control
                        )
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            control.cancel()
        }
    }

    private static func runSync(
        executable: String,
        arguments: [String],
        currentDirectory: String?,
        extraEnvironment: [String: String],
        timeout: TimeInterval,
        control: RunControl
    ) throws -> ProcessResult {
        if control.isCancelled {
            throw ProcessRunnerError.cancelled
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let currentDirectory {
            process.currentDirectoryURL = URL(fileURLWithPath: currentDirectory)
        }

        var environment = ProcessInfo.processInfo.environment
        let home = CLILocator.realHomeDirectory()
        environment["HOME"] = home
        environment["PATH"] = CLILocator.combinedPATH(home: home)
        extraEnvironment.forEach { environment[$0.key] = $0.value }
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        // Headless grok must not wait for a prompt or an approval on stdin.
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            throw ProcessRunnerError.launchFailed(error.localizedDescription)
        }

        let pid = process.processIdentifier
        _ = setpgid(pid, pid)
        control.attach(pid)
        try? stdoutPipe.fileHandleForWriting.close()
        try? stderrPipe.fileHandleForWriting.close()

        let stdoutBuffer = PipeBuffer()
        let stderrBuffer = PipeBuffer()
        let readers = DispatchGroup()
        readers.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            drain(stdoutPipe.fileHandleForReading, into: stdoutBuffer)
            readers.leave()
        }
        readers.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            drain(stderrPipe.fileHandleForReading, into: stderrBuffer)
            readers.leave()
        }

        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline && !control.isCancelled {
            Thread.sleep(forTimeInterval: 0.05)
        }

        if control.isCancelled {
            stop(pid: pid, process: process)
            finishReaders(readers, stdout: stdoutPipe, stderr: stderrPipe)
            throw ProcessRunnerError.cancelled
        }

        if process.isRunning {
            stop(pid: pid, process: process)
            finishReaders(readers, stdout: stdoutPipe, stderr: stderrPipe)
            throw ProcessRunnerError.timedOut
        }

        // The CLI can exit while a child still holds stdout. Do not wait forever for EOF.
        if readers.wait(timeout: .now() + 1.5) == .timedOut {
            stop(pid: pid, process: process)
            finishReaders(readers, stdout: stdoutPipe, stderr: stderrPipe)
        }

        let stdout = decode(stdoutBuffer.snapshot())
        let stderr = decode(stderrBuffer.snapshot())
        return ProcessResult(exitCode: process.terminationStatus, stdout: stdout, stderr: stderr)
    }

    private static func drain(_ handle: FileHandle, into buffer: PipeBuffer) {
        while true {
            let chunk = handle.availableData
            if chunk.isEmpty { break }
            buffer.append(chunk)
        }
    }

    private static func finishReaders(_ readers: DispatchGroup, stdout: Pipe, stderr: Pipe) {
        try? stdout.fileHandleForReading.close()
        try? stderr.fileHandleForReading.close()
        _ = readers.wait(timeout: .now() + 0.4)
    }

    private static func stop(pid: pid_t, process: Process) {
        signalTree(pid, SIGTERM)
        let deadline = Date().addingTimeInterval(0.4)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        signalTree(pid, SIGKILL)
        let killDeadline = Date().addingTimeInterval(0.4)
        while process.isRunning && Date() < killDeadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
    }

    private static func signalTree(_ pid: pid_t, _ signal: Int32) {
        if getpgid(pid) == pid {
            kill(-pid, signal)
        }
        kill(pid, signal)
        for child in descendants(of: pid) {
            kill(child, signal)
        }
    }

    private static func descendants(of pid: pid_t) -> [pid_t] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "pid=,ppid="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard let text = String(data: data, encoding: .utf8) else { return [] }

        var children: [pid_t: [pid_t]] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard parts.count >= 2, let child = pid_t(parts[0]), let parent = pid_t(parts[1]) else { continue }
            children[parent, default: []].append(child)
        }

        var found: [pid_t] = []
        var stack = children[pid] ?? []
        while let next = stack.popLast() {
            found.append(next)
            stack.append(contentsOf: children[next] ?? [])
        }
        return found
    }

    private static func decode(_ data: Data) -> String {
        String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
    }
}

private final class RunControl: @unchecked Sendable {
    private let lock = NSLock()
    private var pid: pid_t = 0
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func attach(_ pid: pid_t) {
        lock.lock()
        self.pid = pid
        let shouldStop = cancelled
        lock.unlock()
        if shouldStop {
            Self.signal(pid, SIGTERM)
        }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let pid = self.pid
        lock.unlock()
        if pid > 0 {
            Self.signal(pid, SIGTERM)
            Self.signal(pid, SIGKILL)
        }
    }

    private static func signal(_ pid: pid_t, _ signal: Int32) {
        if getpgid(pid) == pid {
            kill(-pid, signal)
        }
        kill(pid, signal)
    }
}

private final class PipeBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func append(_ chunk: Data) {
        lock.lock()
        data.append(chunk)
        lock.unlock()
    }

    func snapshot() -> Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}
