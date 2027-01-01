//  HearMeOut — Interview Mode
//

import Foundation

struct InterviewState: Equatable {
    enum Phase: Equatable {
        /// Choosing the audience and the prompt, before anyone is recording.
        case setup
        case answering
        case summary
    }

    var phase: Phase = .setup
    var gaze = GazeState()
    var isPersonalizing = false
    var level: ExposureLevel = .emptyRoom
    var unlockedLevel: ExposureLevel = .emptyRoom
    var scenario: InterviewScenario = InterviewScenario.all[0]
    var nervousnessBefore: Int?
    var remainingSeconds: TimeInterval = InterviewScenario.answerSeconds
    var summary: SessionSummary?
    var trends: [MetricTrend] = []
    var streak = 0
    /// Set when the level the user just finished unlocked the next one.
    var justUnlocked: ExposureLevel?

    var canStart: Bool { nervousnessBefore != nil }

    func isUnlocked(_ level: ExposureLevel) -> Bool {
        level.rawValue <= unlockedLevel.rawValue
    }
}

enum InterviewIntent {
    case appear
    case disappear
    case personalizeTapped
    case personalizationFinished
    case selectLevel(ExposureLevel)
    case shuffleScenario
    case rateBefore(Int)
    case rateAfter(Int)
    case start
    case finish
    case done
}

@MainActor
protocol InterviewViewModelProtocol: ObservableObject {
    var state: InterviewState { get }
    func send(_ intent: InterviewIntent)
    func makePersonalizationViewModel() -> PersonalizationViewModel
}

/// Drives one round of interview practice: pick an audience and a prompt,
/// answer it for a minute, then read one piece of advice about it.
@MainActor
final class InterviewViewModel: InterviewViewModelProtocol {
    @Published private(set) var state = InterviewState()

    private let gaze: GazeSession
    private let recognizer = SpeechRecognizer()
    private let store: SessionStore

    private var segments: [SpeechSegment] = []
    private var startedAt: Date?
    private var countdown: Task<Void, Never>?
    private var savedRecord: SessionRecord?

    init(gaze: GazeSession = GazeSession(), store: SessionStore = .shared) {
        self.gaze = gaze
        self.store = store
        state.unlockedLevel = store.unlockedExposureLevel
        state.level = state.unlockedLevel
        state.streak = store.streak
        state.scenario = InterviewScenario.all.randomElement() ?? InterviewScenario.all[0]

        gaze.onStateChange = { [weak self] gazeState in
            guard let self else { return }
            state.gaze = gazeState
            // Without a trained model there's nothing to show, so send the
            // user straight into personalization.
            if gazeState.status == .needsPersonalization, state.phase != .summary {
                state.isPersonalizing = true
            }
        }

        recognizer.onSegmentsChange = { [weak self] segments in
            self?.segments = segments
        }
        // Gaze means different things while talking and while listening, so
        // the session needs to know which is happening.
        recognizer.onVoiceActivityChange = { [weak self] isSpeaking in
            self?.gaze.setSpeaking(isSpeaking)
        }
    }

    func send(_ intent: InterviewIntent) {
        switch intent {
        case .appear:
            state.unlockedLevel = store.unlockedExposureLevel
            state.streak = store.streak
            Task { await gaze.start() }

        case .disappear:
            countdown?.cancel()
            recognizer.stopTranscribing()
            gaze.stop()

        case .personalizeTapped:
            state.isPersonalizing = true

        case .personalizationFinished:
            state.isPersonalizing = false
            gaze.resetStatistics()

        case let .selectLevel(level):
            guard state.phase == .setup, level.rawValue <= state.unlockedLevel.rawValue else { return }
            state.level = level

        case .shuffleScenario:
            guard state.phase == .setup else { return }
            let others = InterviewScenario.all.filter { $0.id != state.scenario.id }
            state.scenario = others.randomElement() ?? state.scenario

        case let .rateBefore(value):
            state.nervousnessBefore = value

        case let .rateAfter(value):
            rateAfter(value)

        case .start:
            start()

        case .finish:
            finish()

        case .done:
            reset()
        }
    }

    func makePersonalizationViewModel() -> PersonalizationViewModel {
        PersonalizationViewModel(gaze: gaze)
    }

    // MARK: - Session

    private func start() {
        guard state.phase == .setup, state.canStart else { return }
        segments = []
        savedRecord = nil
        startedAt = .now
        gaze.resetStatistics()
        recognizer.resetTranscript()
        recognizer.startTranscribing()
        state.phase = .answering
        state.remainingSeconds = InterviewScenario.answerSeconds
        startCountdown()
    }

    /// One minute, counted down a second at a time. Short sessions are the
    /// ones that actually get repeated.
    private func startCountdown() {
        countdown?.cancel()
        countdown = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                guard state.phase == .answering else { return }
                state.remainingSeconds = max(state.remainingSeconds - 1, 0)
                if state.remainingSeconds == 0 {
                    finish()
                    return
                }
            }
        }
    }

    private func finish() {
        guard state.phase == .answering else { return }
        countdown?.cancel()
        recognizer.stopTranscribing()
        gaze.setSpeaking(false)

        let elapsed = startedAt.map { Date.now.timeIntervalSince($0) } ?? 0
        var summary = SessionSummary(mode: .interview)
        summary.duration = elapsed
        summary.gaze = state.gaze.metrics
        summary.speech = SpeechMetricsBuilder.metrics(segments: segments, elapsedSeconds: elapsed)
        summary.nervousnessBefore = state.nervousnessBefore
        summary.exposureLevel = state.level
        summary.scenarioPrompt = state.scenario.prompt

        state.summary = summary
        state.phase = .summary
        save(summary)
        unlockNextLevelIfEarned()
    }

    private func save(_ summary: SessionSummary) {
        let record = SessionRecord(summary: summary)
        savedRecord = record
        store.add(record)
        state.trends = SessionTrend.make(latest: record, previous: store.previous(before: record))
        state.streak = store.streak
    }

    /// Finishing a full answer at the hardest audience you've faced opens
    /// the next one. Earned, but not gated on a score — the point is to turn
    /// up again, not to pass.
    private func unlockNextLevelIfEarned() {
        guard state.level == state.unlockedLevel,
              let next = state.level.next,
              (state.summary?.duration ?? 0) >= InterviewScenario.answerSeconds * 0.75
        else { return }
        store.unlockedExposureLevel = next
        state.unlockedLevel = next
        state.justUnlocked = next
    }

    private func rateAfter(_ value: Int) {
        state.summary?.nervousnessAfter = value
        guard var record = savedRecord else { return }
        record.nervousnessAfter = value
        record.nervousnessBefore = state.nervousnessBefore
        savedRecord = record
        store.update(record)
        state.trends = SessionTrend.make(latest: record, previous: store.previous(before: record))
    }

    private func reset() {
        state.phase = .setup
        state.summary = nil
        state.trends = []
        state.justUnlocked = nil
        state.nervousnessBefore = nil
        state.remainingSeconds = InterviewScenario.answerSeconds
        state.scenario = InterviewScenario.all.randomElement() ?? state.scenario
        segments = []
        savedRecord = nil
        gaze.resetStatistics()
    }
}
