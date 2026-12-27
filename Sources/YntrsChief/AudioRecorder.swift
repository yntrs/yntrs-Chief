import AVFoundation
import Foundation

enum AudioRecorderError: LocalizedError {
    case permissionDenied
    case failedToStart
    case notRecording

    var errorDescription: String? {
        switch self {
        case .permissionDenied: return L10n.panelNeedMic
        case .failedToStart: return "Αποτυχία έναρξης ηχογράφησης."
        case .notRecording: return "Δεν υπάρχει ενεργή ηχογράφηση."
        }
    }
}

final class AudioRecorder: NSObject, AVAudioRecorderDelegate {
    private var recorder: AVAudioRecorder?
    private(set) var fileURL: URL?

    var isRecording: Bool { recorder?.isRecording == true }

    func start() throws -> URL {
        if Permissions.microphoneState() != .granted {
            throw AudioRecorderError.permissionDenied
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("yntrs-chief-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]

        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = self
        recorder.isMeteringEnabled = true
        guard recorder.record() else {
            throw AudioRecorderError.failedToStart
        }
        self.recorder = recorder
        self.fileURL = url
        return url
    }

    func currentLevel() -> Float {
        guard let recorder, recorder.isRecording else { return 0 }
        recorder.updateMeters()
        let power = recorder.averagePower(forChannel: 0)
        let minDb: Float = -50
        if power < minDb { return 0 }
        if power >= 0 { return 1 }
        return (power - minDb) / -minDb
    }

    func averagePower() -> Float {
        guard let recorder, recorder.isRecording else { return -160 }
        recorder.updateMeters()
        return recorder.averagePower(forChannel: 0)
    }

    func stop() throws -> URL {
        guard let recorder, let fileURL else {
            throw AudioRecorderError.notRecording
        }
        recorder.stop()
        self.recorder = nil
        return fileURL
    }

    func cancel() {
        recorder?.stop()
        recorder = nil
        if let fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
        fileURL = nil
    }
}
