import AVFoundation
import Foundation

enum AudioRecorderError: LocalizedError {
    case permissionDenied
    case failedToStart
    case notRecording

    var errorDescription: String? {
        switch self {
        case .permissionDenied: return L10n.panelNeedMic
        case .failedToStart: return "Could not start recording."
        case .notRecording: return "No recording is active."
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

    struct MeterSample {
        var average: Float
        var peak: Float
        var level: Float
    }

    func currentLevel() -> Float {
        sample().level
    }

    func averagePower() -> Float {
        sample().average
    }

    func sample() -> MeterSample {
        guard let recorder, recorder.isRecording else {
            return MeterSample(average: -160, peak: -160, level: 0)
        }
        recorder.updateMeters()
        let average = recorder.averagePower(forChannel: 0)
        let peak = recorder.peakPower(forChannel: 0)
        let minDb: Float = -50
        let level: Float
        if average < minDb {
            level = 0
        } else if average >= 0 {
            level = 1
        } else {
            level = (average - minDb) / -minDb
        }
        return MeterSample(average: average, peak: peak, level: level)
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
