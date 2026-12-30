import Darwin
import Foundation
import YntrsChiefCore

final class WhisperServer {
    static let shared = WhisperServer()

    private let lock = NSLock()
    private var process: Process?
    private var port: Int?
    private var modelPath: String?
    private var binaryPath: String?

    private init() {}

    func warmUp(settings: SettingsStore) {
        DispatchQueue.global(qos: .utility).async {
            _ = self.ensureRunning(settings: settings)
        }
    }

    func transcribe(audioURL: URL, settings: SettingsStore) async -> String? {
        guard ensureRunning(settings: settings), let port = currentPort() else { return nil }
        let duration = WhisperAudioContext.durationSeconds(ofWAVFile: audioURL.path) ?? 0
        let audioContext = WhisperAudioContext.frames(forDurationSeconds: duration)

        let boundary = "yntrs-\(UUID().uuidString)"
        var body = Data()
        func appendField(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }
        appendField("language", WhisperCommand.language)
        appendField("translate", "false")
        appendField("response_format", "json")
        appendField("temperature", "0.0")
        appendField("temperature_inc", "0.0")
        appendField("beam_size", "1")
        appendField("best_of", "1")
        if audioContext > 0 {
            appendField("audio_ctx", "\(audioContext)")
        }

        guard let fileData = try? Data(contentsOf: audioURL) else { return nil }
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"clip.wav\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/wav\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/inference")!)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        request.timeoutInterval = 120

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let text = object["text"] as? String {
                return WhisperCommand.sanitize(text)
            }
            return WhisperCommand.sanitize(String(data: data, encoding: .utf8) ?? "")
        } catch {
            return nil
        }
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        process?.terminate()
        process = nil
        port = nil
    }

    private func currentPort() -> Int? {
        lock.lock()
        defer { lock.unlock() }
        return port
    }

    @discardableResult
    private func ensureRunning(settings: SettingsStore) -> Bool {
        let engine = settings.resolvedWhisperEngine()
        guard engine == .whisperCPP else { return false }
        guard let model = settings.resolvedWhisperModelPath(), !model.isEmpty else { return false }
        guard let server = CLILocator.resolveWhisperServer(whisperCLIPath: settings.resolvedWhisperPath()) else {
            return false
        }

        lock.lock()
        if let process, process.isRunning, modelPath == model, binaryPath == server, port != nil {
            lock.unlock()
            return true
        }
        process?.terminate()
        process = nil
        lock.unlock()

        guard let chosenPort = freePort() else { return false }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: server)
        task.arguments = WhisperCommand.serverArguments(modelPath: model, port: chosenPort)
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        var environment = ProcessInfo.processInfo.environment
        let home = CLILocator.realHomeDirectory()
        environment["HOME"] = home
        environment["PATH"] = CLILocator.combinedPATH(home: home)
        task.environment = environment

        do {
            try task.run()
        } catch {
            return false
        }

        let ready = waitUntilReady(port: chosenPort, timeout: 20)
        lock.lock()
        if ready {
            process = task
            port = chosenPort
            modelPath = model
            binaryPath = server
        } else {
            task.terminate()
        }
        lock.unlock()
        return ready
    }

    private func waitUntilReady(port: Int, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if canConnect(port: port) { return true }
            usleep(80_000)
        }
        return false
    }

    private func canConnect(port: Int) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(UInt16(port).bigEndian)
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let result = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }

    private func freePort() -> Int? {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bindResult = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else { return nil }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                getsockname(fd, sockPtr, &length)
            }
        }
        guard nameResult == 0 else { return nil }
        return Int(UInt16(bigEndian: addr.sin_port))
    }
}
