//  HearMeOut — gaze personalization
//

import Foundation

struct PersonalizationState: Equatable {
    enum Phase: Equatable {
        case intro
        case collecting(stepIndex: Int, isRecording: Bool)
        case training
        case finished(accuracy: Double)
        case failed(String)
    }

    var phase: Phase = .intro
    /// Bumps on every step change; the view uses it to trigger haptics.
    var stepChangeCount = 0
}

enum PersonalizationIntent {
    case start
    case cancel
}

/// One thing the user is asked to look at while the app collects eye patches.
struct PersonalizationStep: Equatable {
    let zone: GazeZone
    let instruction: String
    /// Where to draw the dot for on-screen steps (unit coordinates); nil for
    /// off-screen steps, which show an arrow instead.
    let dot: CGPoint?
    /// Time to move the eyes before samples count.
    let settle: TimeInterval
    let collect: TimeInterval
}

@MainActor
protocol PersonalizationViewModelProtocol: ObservableObject {
    var state: PersonalizationState { get }
    var steps: [PersonalizationStep] { get }
    func send(_ intent: PersonalizationIntent)
}

/// Drives "Tune to my eyes": asks the user to look at each zone, collects
/// labeled eye patches from the running `GazeSession`, then trains a personal
/// Core ML model with `PersonalGazeTrainer`.
@MainActor
final class PersonalizationViewModel: PersonalizationViewModelProtocol {
    @Published private(set) var state = PersonalizationState()

    let steps: [PersonalizationStep] = {
        // Looking at the screen: the middle and each corner, so the model
        // sees the whole range of "engaged" eye positions.
        let onScreen = [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.15, y: 0.15), CGPoint(x: 0.85, y: 0.15),
                        CGPoint(x: 0.15, y: 0.85), CGPoint(x: 0.85, y: 0.85), CGPoint(x: 0.5, y: 0.5)]
            .map {
                PersonalizationStep(zone: .center, instruction: "Follow the dot", dot: $0, settle: 0.7, collect: 1.0)
            }

        // The other half of the training set: what each direction of
        // "not looking at the screen" looks like. The arrow shows where, so
        // the text only has to name the target.
        let away: [PersonalizationStep] = [
            PersonalizationStep(zone: .left, instruction: "Look left, past the screen", dot: nil, settle: 1.2, collect: 2.0),
            PersonalizationStep(zone: .right, instruction: "Look right, past the screen", dot: nil, settle: 1.2, collect: 2.0),
            PersonalizationStep(zone: .up, instruction: "Look up, above the screen", dot: nil, settle: 1.2, collect: 2.0),
            PersonalizationStep(zone: .down, instruction: "Look down, at your lap", dot: nil, settle: 1.2, collect: 2.0),
        ]
        return onScreen + away
    }()

    private let gaze: GazeSession
    private var samples: [GazeTrainingSample] = []
    private var runTask: Task<Void, Never>?

    init(gaze: GazeSession) {
        self.gaze = gaze
    }

    func send(_ intent: PersonalizationIntent) {
        switch intent {
        case .start:
            runTask?.cancel()
            samples = []
            runTask = Task { await run() }
        case .cancel:
            runTask?.cancel()
            gaze.stopCollecting()
        }
    }

    private func run() async {
        for (index, step) in steps.enumerated() {
            state.phase = .collecting(stepIndex: index, isRecording: false)
            state.stepChangeCount += 1
            guard await sleep(step.settle) else { return }

            state.phase = .collecting(stepIndex: index, isRecording: true)
            gaze.startCollecting { [weak self] result in
                self?.samples += result.eyes.map { GazeTrainingSample(eye: $0, zone: step.zone) }
            }
            guard await sleep(step.collect) else { return }
            gaze.stopCollecting()
        }
        state.stepChangeCount += 1

        state.phase = .training
        do {
            let accuracy = try await PersonalGazeTrainer.train(on: samples)
            await gaze.reloadClassifier()
            state.phase = .finished(accuracy: accuracy)
        } catch {
            state.phase = .failed(error.localizedDescription)
        }
    }

    /// Returns false if the flow was cancelled while waiting.
    private func sleep(_ seconds: TimeInterval) async -> Bool {
        do {
            try await Task.sleep(for: .seconds(seconds))
            return true
        } catch {
            return false
        }
    }
}
