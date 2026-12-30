//  HearMeOut — Core ML gaze pipeline
//

import CoreML
import Vision

/// Runs a compiled Core ML eye-patch classifier through Vision.
///
/// Both the bundled model (trained offline with Create ML on MPIIGaze) and
/// the personal model (trained on-device with Create ML Components) have the
/// same shape: image in, `GazeZone` raw value out. So one type serves both.
struct GazeClassifier: Sendable {
    enum Source: Sendable, Equatable {
        /// Shipped with the app, trained on the MPIIGaze dataset.
        case bundled
        /// Trained on this device from the user's own eyes.
        case personal
    }

    let source: Source
    private let request: CoreMLRequest

    init(compiledModelURL: URL, source: Source) throws {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        let model = try MLModel(contentsOf: compiledModelURL, configuration: configuration)

        var request = CoreMLRequest(model: try CoreMLModelContainer(model: model, featureProvider: nil))
        // Eye patches are 60×36; stretch rather than crop so the whole eye
        // (both corners) always reaches the model.
        request.cropAndScaleAction = .scaleToFill
        self.request = request
        self.source = source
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
