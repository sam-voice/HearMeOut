//  HearMeOut — Reading Mode
//

import Foundation

struct ReadingState: Equatable {
    var passage: ReadingPassage
    var tracker: ReadingTracker
    var isRecording = false
    /// Live pace while reading, so the user can correct in the moment.
    var speech = SpeechMetrics()
    var summary: SessionSummary?
    var trends: [MetricTrend] = []
    var streak = 0

    init(passage: ReadingPassage) {
        self.passage = passage
        tracker = ReadingTracker(passage: passage)
    }

    var isShowingSummary: Bool { summary != nil }
}

enum ReadingIntent {
    case appear
    case disappear
    case selectPassage(ReadingPassage)
    case toggleRecording
    case rateAfter(Int)
    case dismissSummary
}

@MainActor
protocol ReadingViewModelProtocol: ObservableObject {
    var state: ReadingState { get }
    func send(_ intent: ReadingIntent)
}

/// Reading Mode: speech recognition follows the passage word by word and
/// measures how it was delivered. This mode is microphone-only — it never
/// touches the camera.
@MainActor
final class ReadingViewModel: ReadingViewModelProtocol {
    @Published private(set) var state: ReadingState

    private let recognizer = SpeechRecognizer()
    private let store: SessionStore

    private var segments: [SpeechSegment] = []
    private var startedAt: Date?
    private var savedRecord: SessionRecord?

    init(passage: ReadingPassage = ReadingPassage.all[0], store: SessionStore = .shared) {
        self.store = store
        state = ReadingState(passage: passage)
        recognizer.onTranscriptChange = { [weak self] transcript in
            self?.handle(transcript: transcript)
        }
        recognizer.onSegmentsChange = { [weak self] segments in
            self?.handle(segments: segments)
        }
    }

    func send(_ intent: ReadingIntent) {
        switch intent {
        case .appear:
            state.streak = store.streak

        case .disappear:
            stopRecording(finishing: false)
            recognizer.onTranscriptChange = nil
            recognizer.onSegmentsChange = nil

        case let .selectPassage(passage):
            stopRecording(finishing: false)
            let streak = state.streak
            state = ReadingState(passage: passage)
            state.streak = streak
            recognizer.resetTranscript()

        case .toggleRecording:
            state.isRecording ? stopRecording(finishing: true) : startRecording()

        case let .rateAfter(value):
            rateAfter(value)

        case .dismissSummary:
            state.summary = nil
            state.trends = []
            savedRecord = nil
        }
    }

    // MARK: - Recording

    private func startRecording() {
        state.tracker.reset()
        state.summary = nil
        state.trends = []
        segments = []
        savedRecord = nil
        state.speech = SpeechMetrics()
        startedAt = .now
        recognizer.resetTranscript()
        recognizer.startTranscribing()
        state.isRecording = true
    }

    private func stopRecording(finishing: Bool) {
        guard state.isRecording else { return }
        recognizer.stopTranscribing()
        state.isRecording = false
        guard finishing else { return }
        finish()
    }

    private func finish() {
        let elapsed = startedAt.map { Date.now.timeIntervalSince($0) } ?? 0
        let speech = SpeechMetricsBuilder.metrics(segments: segments, elapsedSeconds: elapsed)
        state.speech = speech

        var summary = SessionSummary(mode: .reading)
        summary.duration = elapsed
        summary.speech = speech
        summary.readingAccuracy = state.tracker.accuracy
        summary.wordsRead = state.tracker.readCount
        summary.passageWordCount = state.tracker.words.count

        state.summary = summary

        let record = SessionRecord(summary: summary)
        savedRecord = record
        store.add(record)
        state.trends = SessionTrend.make(latest: record, previous: store.previous(before: record))
        state.streak = store.streak
    }

    private func rateAfter(_ value: Int) {
        state.summary?.nervousnessAfter = value
        guard var record = savedRecord else { return }
        record.nervousnessAfter = value
        savedRecord = record
        store.update(record)
        state.trends = SessionTrend.make(latest: record, previous: store.previous(before: record))
    }

    // MARK: - Recognition

    /// Speech recognition revises its partial results, so the tracker
    /// re-aligns the whole transcript on every update.
    private func handle(transcript: String) {
        guard state.isRecording else { return }
        state.tracker.update(transcript: transcript)
        if state.tracker.isFinished {
            stopRecording(finishing: true)
        }
    }

    private func handle(segments: [SpeechSegment]) {
        guard state.isRecording else { return }
        self.segments = segments
        let elapsed = startedAt.map { Date.now.timeIntervalSince($0) } ?? 0
        state.speech = SpeechMetricsBuilder.metrics(segments: segments, elapsedSeconds: elapsed)
    }
}
