//  HearMeOut — Core ML gaze pipeline
//

import CoreImage
import Observation
import Synchronization

/// The one object screens talk to for gaze tracking. Owns the camera and the
/// Core ML pipeline and publishes a steady, UI-ready answer.
///
/// Used by Interview Mode (keep eye contact) and Reading Mode (keep your eyes
/// on the text); both just read `status` and `eyesOnScreenRatio`.
@MainActor
@Observable
final class GazeSession {
    enum Status: Equatable {
        case idle
        case starting
        case cameraUnavailable(String)
        /// Camera works but no model is available — run personalization.
        case needsPersonalization
        case noFace
        case tracking(GazeZone, confidence: Double)
    }

    private(set) var status: Status = .idle
    private(set) var modelSource: GazeClassifier.Source?

    /// Time spent tracked, and the part of it spent looking at the screen.
    private(set) var trackedSeconds: TimeInterval = 0
    private(set) var onScreenSeconds: TimeInterval = 0

    var eyesOnScreenRatio: Double {
        trackedSeconds > 0 ? onScreenSeconds / trackedSeconds : 0
    }

    var isLookingAtScreen: Bool {
        if case let .tracking(zone, _) = status { return zone.isOnScreen }
        return false
    }

    let camera = CameraFeed()

    private let engine = GazeEngine()
    private var smoother = GazeDistributionSmoother()
    private var lastFrameTime: TimeInterval?
    /// Set while personalization is collecting eye patches.
    private var sampleCollector: ((FaceGazeResult) -> Void)?

    /// Classifying both eyes runs well under real time, but there's no need
    /// to burn battery on every 30/60 fps frame.
    private let minimumFrameInterval: TimeInterval = 1.0 / 15
    private let gate = FrameGate()

    func start() async {
        guard status == .idle || isCameraError else { return }
        status = .starting
        await reloadClassifier()

        camera.onFrame = { [weak self, engine, gate, minimumFrameInterval] image, timestamp in
            // Drop the frame if the previous one is still being processed.
            guard gate.tryEnter(at: timestamp, minimumInterval: minimumFrameInterval) else { return }
            let frame = SendableImage(image: image)
            Task {
                let result = await engine.process(frame.image, timestamp: timestamp)
                gate.leave()
                await self?.handle(result, timestamp: timestamp)
            }
        }

        do {
            try await camera.start()
            if status == .starting {
                status = modelSource == nil ? .needsPersonalization : .noFace
            }
        } catch CameraFeed.CameraError.notAuthorized {
            status = .cameraUnavailable("Allow camera access in Settings to get eye-contact feedback.")
        } catch {
            status = .cameraUnavailable("The front camera isn't available.")
        }
    }

    func stop() {
        camera.stop()
        camera.onFrame = nil
        sampleCollector = nil
        smoother.reset()
        lastFrameTime = nil
        status = .idle
    }

    func resetStatistics() {
        trackedSeconds = 0
        onScreenSeconds = 0
    }

    /// Picks up a newly trained personal model (or falls back to the bundled one).
    func reloadClassifier() async {
        let classifier = GazeModelStore.loadBestClassifier()
        modelSource = classifier?.source
        await engine.setClassifier(classifier)
        smoother.reset()
        if classifier == nil, status != .idle, !isCameraError {
            status = .needsPersonalization
        }
    }

    /// Routes every face result to `collector` until `stopCollecting()`.
    /// Works even without a model, which is how the very first personal
    /// model gets its training data.
    func startCollecting(_ collector: @escaping (FaceGazeResult) -> Void) {
        sampleCollector = collector
    }

    func stopCollecting() {
        sampleCollector = nil
    }

    private var isCameraError: Bool {
        if case .cameraUnavailable = status { return true }
        return false
    }

    private func handle(_ frame: GazeFrame, timestamp: TimeInterval) {
        guard status != .idle else { return }
        defer { lastFrameTime = timestamp }

        switch frame {
        case .noFace:
            smoother.reset()
            if modelSource != nil { status = .noFace }

        case let .face(result):
            sampleCollector?(result)

            guard let distribution = result.distribution else {
                status = .needsPersonalization
                return
            }
            guard let smoothed = smoother.update(with: distribution, at: timestamp) else { return }
            status = .tracking(smoothed.zone, confidence: smoothed.confidence)

            if let lastFrameTime, timestamp > lastFrameTime, timestamp - lastFrameTime < 1 {
                let elapsed = timestamp - lastFrameTime
                trackedSeconds += elapsed
                if smoothed.zone.isOnScreen { onScreenSeconds += elapsed }
            }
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
