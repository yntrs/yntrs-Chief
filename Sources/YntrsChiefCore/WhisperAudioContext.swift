import Foundation

public enum WhisperAudioContext {
    /// whisper.cpp uses 50 encoder frames per second, with a 30 s / 1500-frame window.
    public static func frames(forDurationSeconds duration: Double) -> Int {
        guard duration > 0 else { return 0 }
        let frames = Int(ceil(duration * 50.0)) + 64
        return min(1500, max(128, frames))
    }

    public static func durationSeconds(ofWAVFile path: String) -> Double? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: 44), header.count >= 44 else { return nil }
        let bytes = [UInt8](header)
        guard bytes[0] == 0x52, bytes[1] == 0x49, bytes[2] == 0x46, bytes[3] == 0x46 else { return nil }

        let sampleRate = u32(bytes, 24)
        let channels = u16(bytes, 22)
        let bits = u16(bytes, 34)
        guard sampleRate > 0, channels > 0, bits > 0 else { return nil }

        let fileSize = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.intValue ?? 0
        let dataBytes = max(0, fileSize - 44)
        let bytesPerSecond = Int(sampleRate) * Int(channels) * Int(bits) / 8
        guard bytesPerSecond > 0 else { return nil }
        return Double(dataBytes) / Double(bytesPerSecond)
    }

    private static func u16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
    }

    private static func u32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | UInt32(bytes[offset + 1]) << 8
            | UInt32(bytes[offset + 2]) << 16
            | UInt32(bytes[offset + 3]) << 24
    }
}
