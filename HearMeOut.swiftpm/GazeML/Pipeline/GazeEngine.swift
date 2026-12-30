//  HearMeOut — Core ML gaze pipeline
//

import CoreImage
import Foundation

/// The result of analyzing one camera frame.
enum GazeFrame: Sendable {
    case noFace
    case face(FaceGazeResult)
}

struct FaceGazeResult: Sendable {
    /// The eye patches the classifier saw. The personalization flow keeps
    /// these as training images.
    let eyes: [EyePatch]
    /// Combined per-zone probability, or nil when no classifier is loaded yet.
    let distribution: GazeDistribution?
    let headYaw: Double
    let headPitch: Double
    let timestamp: TimeInterval
}

/// Camera frame → Vision face landmarks → eye patches → Core ML → zone
/// probabilities. An actor so frames are processed one at a time off the
/// main thread; `GazeSession` drops frames that arrive while it's busy.
actor GazeEngine {
    private let extractor = EyePatchExtractor()
    private var classifier: GazeClassifier?

    /// Beyond this head turn the eyes are badly foreshortened and the user is
    /// clearly facing away, so the head pose alone decides.
    private let headTurnLimit: Double = 35

    func setClassifier(_ classifier: GazeClassifier?) {
        self.classifier = classifier
    }

    func process(_ image: CIImage, timestamp: TimeInterval) async -> GazeFrame {
        guard
            let measurement = try? await extractor.measure(image),
            !measurement.eyes.isEmpty
        else {
            return .noFace
        }

        return .face(FaceGazeResult(
            eyes: measurement.eyes,
            distribution: await distribution(for: measurement),
            headYaw: measurement.headYaw,
            headPitch: measurement.headPitch,
            timestamp: timestamp
        ))
    }

    private func distribution(for measurement: FaceMeasurement) async -> GazeDistribution? {
        guard let classifier else { return nil }

        if abs(measurement.headYaw) > headTurnLimit {
            // Off-screen either way; only the reported side depends on the
            // yaw sign. Verify the side on a device if direction hints matter.
            return measurement.headYaw > 0 ? [.left: 1] : [.right: 1]
        }

        // Average both eyes: each is noisy alone, and blinks or glare usually
        // affect only one of them.
        var combined: GazeDistribution = [:]
        var count = 0.0
        for eye in measurement.eyes {
            guard let single = try? await classifier.distribution(for: eye) else { continue }
            combined.merge(single, uniquingKeysWith: +)
            count += 1
        }
        guard count > 0 else { return nil }
        return combined.mapValues { $0 / count }
    }
}
