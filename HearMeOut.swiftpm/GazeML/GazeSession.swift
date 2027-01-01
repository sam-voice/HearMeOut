//  HearMeOut — Core ML gaze pipeline
//

import CoreImage
import Foundation
import Synchronization

/// Owns the camera and the Core ML pipeline, and publishes a steady,
/// UI-ready `GazeState`. View models observe it through `onStateChange`.
///
/// Nothing here draws: the camera feed is never shown to the user, it only
/// feeds the classifier.
@MainActor
final class GazeSession {
    private(set) var state = GazeState() {
        didSet {
            guard state != oldValue else { return }
            onStateChange?(state)
        }
    }

    /// Called on the main actor whenever `state` changes.
    var onStateChange: (@MainActor (GazeState) -> Void)?

    private let camera = CameraFeed()
    private let engine = GazeEngine()
    private var smoother = GazeDistributionSmoother()
    private var metrics = GazeMetricsAccumulator()
    private var hasClassifier = false
    private var lastFrameTime: TimeInterval?
    /// Set while personalization is collecting eye patches.
    private var sampleCollector: ((FaceGazeResult) -> Void)?

    /// Classifying both eyes runs well under real time, but there's no need
    /// to burn battery on every camera frame.
    private let minimumFrameInterval: TimeInterval = 1.0 / 15
    private let gate = FrameGate()

    func start() async {
        guard state.status == .idle || isUnavailable else { return }
        state.status = .starting
        await reloadClassifier()

        camera.onFrame = { [weak self, engine, gate, minimumFrameInterval] image, timestamp in
            // Drop the frame if the previous one is still being processed.
            guard gate.tryEnter(at: timestamp, minimumInterval: minimumFrameInterval) else { return }
            let frame = SendableImage(image: image)
            Task {
                let result = await engine.process(frame.image)
                gate.leave()
                await self?.handle(result, timestamp: timestamp)
            }
        }

        do {
            try await camera.start()
            if state.status == .starting {
                state.status = hasClassifier ? .noFace : .needsPersonalization
            }
        } catch CameraFeed.CameraError.notAuthorized {
            state.status = .unavailable("Allow camera access in Settings to get eye-contact feedback.")
        } catch {
            state.status = .unavailable("The front camera isn't available.")
        }
    }

    func stop() {
        camera.stop()
        camera.onFrame = nil
        sampleCollector = nil
        smoother.reset()
        metrics.reset()
        lastFrameTime = nil
        state = GazeState()
    }

    func resetStatistics() {
        metrics.reset()
        state.metrics = metrics.metrics
        state.isEngaged = metrics.isEngaged
    }

    /// Tells the session whether the microphone currently hears the user.
    /// Gaze is scored against a different target band while speaking than
    /// while listening, so this changes what "good" means.
    func setSpeaking(_ isSpeaking: Bool) {
        state.isSpeaking = isSpeaking
    }

    /// Picks up a newly trained personal model.
    func reloadClassifier() async {
        let classifier = GazeModelStore.loadClassifier()
        hasClassifier = classifier != nil
        await engine.setClassifier(classifier)
        smoother.reset()
        if !hasClassifier, state.status != .idle, !isUnavailable {
            state.status = .needsPersonalization
        }
    }

    /// Routes every face result to `collector` until `stopCollecting()`.
    /// Works without a model, which is how the first personal model gets
    /// its training data.
    func startCollecting(_ collector: @escaping (FaceGazeResult) -> Void) {
        sampleCollector = collector
    }

    func stopCollecting() {
        sampleCollector = nil
    }

    private var isUnavailable: Bool {
        if case .unavailable = state.status { return true }
        return false
    }

    private func handle(_ frame: GazeFrame, timestamp: TimeInterval) {
        guard state.status != .idle else { return }
        defer { lastFrameTime = timestamp }

        switch frame {
        case .noFace:
            smoother.reset()
            metrics.faceLost()
            state.isEngaged = false
            if hasClassifier { state.status = .noFace }

        case let .face(result):
            sampleCollector?(result)

            guard let distribution = result.distribution else {
                state.status = .needsPersonalization
                return
            }
            guard let smoothed = smoother.update(with: distribution, at: timestamp) else { return }
            state.status = .tracking(smoothed.zone, confidence: smoothed.confidence)

            // Skip the gap after a dropped frame or a lost face: it says
            // nothing about where the user was looking.
            if let lastFrameTime, timestamp > lastFrameTime, timestamp - lastFrameTime < 1 {
                metrics.add(
                    zone: smoothed.zone,
                    elapsed: timestamp - lastFrameTime,
                    isSpeaking: state.isSpeaking
                )
                state.metrics = metrics.metrics
            }
            state.isEngaged = metrics.isEngaged
        }
    }
}

/// Lets only one frame through the pipeline at a time, at most every
/// `minimumInterval` seconds. Called from the camera's frame queue.
private final class FrameGate: Sendable {
    private struct State {
        var isBusy = false
        var lastEntry: TimeInterval = -.infinity
    }

    private let state = Mutex(State())

    func tryEnter(at timestamp: TimeInterval, minimumInterval: TimeInterval) -> Bool {
        state.withLock { state in
            guard !state.isBusy, timestamp - state.lastEntry >= minimumInterval else { return false }
            state.isBusy = true
            state.lastEntry = timestamp
            return true
        }
    }

    func leave() {
        state.withLock { $0.isBusy = false }
    }
}

/// `CIImage` is immutable, but not declared `Sendable`; this carries one
/// camera frame from the capture queue into the `GazeEngine` actor.
private struct SendableImage: @unchecked Sendable {
    let image: CIImage
}
