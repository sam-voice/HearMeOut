//  HearMeOut — Core ML gaze pipeline
//

import CoreML
import Vision

/// Runs a compiled Core ML eye-patch classifier through Vision:
/// image in, `GazeZone` out.
struct GazeClassifier: Sendable {
    private let request: CoreMLRequest

    init(compiledModelURL: URL) throws {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        let model = try MLModel(contentsOf: compiledModelURL, configuration: configuration)

        var request = CoreMLRequest(model: try CoreMLModelContainer(model: model, featureProvider: nil))
        // Eye patches are 60×36; stretch rather than crop so the whole eye
        // (both corners) always reaches the model.
        request.cropAndScaleAction = .scaleToFill
        self.request = request
    }

    /// Probability per zone for one eye, already mapped back from the
    /// canonical orientation (see `EyePatch.isFlipped`).
    func distribution(for eye: EyePatch) async throws -> GazeDistribution {
        let observations = try await request.perform(on: eye.image)

        var distribution: GazeDistribution = [:]
        for case let observation as ClassificationObservation in observations {
            guard let zone = GazeZone(rawValue: observation.identifier) else { continue }
            distribution[zone] = Double(observation.confidence)
        }
        distribution = distribution.normalized
        return eye.isFlipped ? distribution.mirrored : distribution
    }
}
