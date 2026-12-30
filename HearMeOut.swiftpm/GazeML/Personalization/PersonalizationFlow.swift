//  HearMeOut — Core ML gaze pipeline
//

import Foundation
import Observation

/// Drives the "Tune to my eyes" flow: asks the user to look at each zone,
/// collects labeled eye patches from the running `GazeSession`, then trains
/// a personal Core ML model with `PersonalGazeTrainer`.
@MainActor
@Observable
final class PersonalizationFlow {
    struct Step: Equatable {
        let zone: GazeZone
        let instruction: String
        /// Where to draw the dot for on-screen steps (unit coordinates);
        /// nil for off-screen steps, which show an arrow instead.
        let dot: CGPoint?
        /// Time to move the eyes before samples count.
        let settle: TimeInterval
        let collect: TimeInterval
    }

    enum Phase: Equatable {
        case intro
        case collecting(stepIndex: Int, isRecording: Bool)
        case training
        case finished(accuracy: Double)
        case failed(String)
    }

    private(set) var phase: Phase = .intro
    /// Bumps on every step change; the view uses it to trigger haptics.
    private(set) var stepChangeCount = 0

    let steps: [Step] = {
        let onScreen = [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.15, y: 0.15), CGPoint(x: 0.85, y: 0.15),
                        CGPoint(x: 0.15, y: 0.85), CGPoint(x: 0.85, y: 0.85), CGPoint(x: 0.5, y: 0.5)]
        let dots = onScreen.map {
            Step(zone: .center, instruction: "Look at the dot", dot: $0, settle: 0.7, collect: 1.0)
        }
        let away: [Step] = [
            Step(zone: .left, instruction: "Look past the LEFT edge of your device.\nHold until it vibrates.", dot: nil, settle: 1.2, collect: 2.0),
            Step(zone: .right, instruction: "Look past the RIGHT edge of your device.\nHold until it vibrates.", dot: nil, settle: 1.2, collect: 2.0),
            Step(zone: .up, instruction: "Look ABOVE your device, at the wall.\nHold until it vibrates.", dot: nil, settle: 1.2, collect: 2.0),
            Step(zone: .down, instruction: "Look DOWN at your lap, below the device.\nHold until it vibrates.", dot: nil, settle: 1.2, collect: 2.0),
        ]
        return dots + away
    }()

    var currentStep: Step? {
        if case let .collecting(index, _) = phase { return steps[index] }
        return nil
    }

    private var samples: [GazeTrainingSample] = []
    private var runTask: Task<Void, Never>?

    func start(using session: GazeSession) {
        runTask?.cancel()
        samples = []
        runTask = Task { await run(using: session) }
    }

    func cancel(using session: GazeSession) {
        runTask?.cancel()
        session.stopCollecting()
    }

    private func run(using session: GazeSession) async {
        for (index, step) in steps.enumerated() {
            phase = .collecting(stepIndex: index, isRecording: false)
            stepChangeCount += 1
            guard await sleep(step.settle) else { return }

            phase = .collecting(stepIndex: index, isRecording: true)
            session.startCollecting { [weak self] result in
                self?.samples += result.eyes.map { GazeTrainingSample(eye: $0, zone: step.zone) }
            }
            guard await sleep(step.collect) else { return }
            session.stopCollecting()
        }
        stepChangeCount += 1

        phase = .training
        do {
            let report = try await PersonalGazeTrainer.train(on: samples)
            await session.reloadClassifier()
            phase = .finished(accuracy: report.validationAccuracy)
        } catch {
            phase = .failed(error.localizedDescription)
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
