//  HearMeOut — what one practice session produced
//

import Foundation

enum PracticeMode: String, Codable, Sendable, Hashable {
    case interview
    case reading

    var title: String {
        switch self {
        case .interview: "Interview practice"
        case .reading: "Reading practice"
        }
    }
}

/// Everything the summary screen needs about the session that just ended.
struct SessionSummary: Equatable, Sendable {
    var mode: PracticeMode
    var date: Date = .now
    var duration: TimeInterval = 0
    /// Interview mode only.
    var gaze: GazeMetrics?
    var speech: SpeechMetrics?
    /// Reading mode only.
    var readingAccuracy: Double?
    var wordsRead: Int?
    var passageWordCount: Int?
    var nervousnessBefore: Int?
    var nervousnessAfter: Int?
    var exposureLevel: ExposureLevel?
    var scenarioPrompt: String?

    /// Eye contact is only meaningful when somebody was looking back.
    var scoresEyeContact: Bool {
        guard let gaze, gaze.hasEnoughData else { return false }
        return exposureLevel?.scoresEyeContact ?? true
    }
}

/// The slice of a session that's worth keeping. Sessions are stored so the
/// user can see a change over time — a single score tells you nothing about
/// whether you're getting better, and a visible delta is most of what brings
/// people back to practise again.
struct SessionRecord: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let date: Date
    let mode: PracticeMode
    let durationSeconds: Double

    var eyeContactRatio: Double?
    var meanLookSeconds: Double?
    var returnsPerMinute: Double?
    var wordsPerMinute: Double?
    var fillersPerMinute: Double?
    var readingAccuracy: Double?
    var nervousnessBefore: Int?
    var nervousnessAfter: Int?
    var exposureLevel: Int?

    init(summary: SessionSummary, id: UUID = UUID()) {
        self.id = id
        date = summary.date
        mode = summary.mode
        durationSeconds = summary.duration
        if summary.scoresEyeContact, let gaze = summary.gaze {
            eyeContactRatio = gaze.primaryRatio
            meanLookSeconds = gaze.meanLookSeconds
            returnsPerMinute = gaze.returnsPerMinute
        }
        if let speech = summary.speech, speech.hasEnoughData {
            wordsPerMinute = speech.wordsPerMinute
            fillersPerMinute = speech.fillersPerMinute
        }
        readingAccuracy = summary.readingAccuracy
        nervousnessBefore = summary.nervousnessBefore
        nervousnessAfter = summary.nervousnessAfter
        exposureLevel = summary.exposureLevel?.rawValue
    }

    /// How much calmer the user felt afterwards, in rating points.
    var nervousnessDrop: Int? {
        guard let before = nervousnessBefore, let after = nervousnessAfter else { return nil }
        return before - after
    }
}
