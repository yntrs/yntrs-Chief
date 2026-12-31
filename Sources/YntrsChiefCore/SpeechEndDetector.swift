import Foundation

/// Ends listening only after speech has actually stopped, then waits the existing pause.
/// A breath or a pause inside a sentence keeps the recording open.
public struct SpeechEndDetector: Equatable {
    /// Clear speech. Quiet speech still counts once talking has started.
    public var startAverage: Float
    public var startPeak: Float
    public var continueAverage: Float
    public var continuePeak: Float
    /// Quiet shorter than this is a breath or a pause in the middle of a sentence.
    public var endOfUtteranceQuiet: TimeInterval
    /// Existing wait after speech has finished, before the request is sent.
    public var pauseBeforeSend: TimeInterval
    public var noSpeechLimit: TimeInterval
    /// Recording may run past this only while the person is still speaking.
    public var safetyLimit: TimeInterval

    public private(set) var heardSpeech = false
    public private(set) var lastSpeechAt: Date?

    public init(
        startAverage: Float = -40,
        startPeak: Float = -34,
        continueAverage: Float = -48,
        continuePeak: Float = -42,
        endOfUtteranceQuiet: TimeInterval = 1.6,
        pauseBeforeSend: TimeInterval = 3.0,
        noSpeechLimit: TimeInterval = 45,
        safetyLimit: TimeInterval = 120
    ) {
        self.startAverage = startAverage
        self.startPeak = startPeak
        self.continueAverage = continueAverage
        self.continuePeak = continuePeak
        self.endOfUtteranceQuiet = endOfUtteranceQuiet
        self.pauseBeforeSend = pauseBeforeSend
        self.noSpeechLimit = noSpeechLimit
        self.safetyLimit = safetyLimit
    }

    public mutating func reset() {
        heardSpeech = false
        lastSpeechAt = nil
    }

    public mutating func observe(average: Float, peak: Float, at now: Date) {
        let talking: Bool
        if heardSpeech {
            talking = average > continueAverage || peak > continuePeak
        } else {
            talking = average > startAverage || peak > startPeak
        }
        if talking {
            heardSpeech = true
            lastSpeechAt = now
        }
    }

    public func isStillSpeaking(at now: Date) -> Bool {
        guard heardSpeech, let lastSpeechAt else { return false }
        return now.timeIntervalSince(lastSpeechAt) < endOfUtteranceQuiet
    }

    public func shouldSend(at now: Date, startedAt: Date) -> Bool {
        guard heardSpeech, let lastSpeechAt else { return false }
        let quiet = now.timeIntervalSince(lastSpeechAt)
        if quiet >= endOfUtteranceQuiet + pauseBeforeSend {
            return true
        }
        // Do not cut someone off at the safety limit while they are still talking.
        if now.timeIntervalSince(startedAt) >= safetyLimit, quiet >= endOfUtteranceQuiet {
            return true
        }
        return false
    }

    public func shouldGiveUpNoSpeech(at now: Date, startedAt: Date) -> Bool {
        !heardSpeech && now.timeIntervalSince(startedAt) >= noSpeechLimit
    }
}
