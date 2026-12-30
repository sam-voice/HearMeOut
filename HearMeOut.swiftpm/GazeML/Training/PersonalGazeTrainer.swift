//  HearMeOut — Core ML gaze pipeline
//

import CoreImage
import CoreML
import CreateMLComponents
import Foundation

/// One labeled eye patch collected during personalization.
struct GazeTrainingSample: Sendable {
    let eye: EyePatch
    /// Where the user was asked to look.
    let zone: GazeZone

    /// The label in the patch's canonical orientation: a flipped patch shows
    /// a mirrored eye, so "looking left" appears as "looking right" in it.
    var canonicalLabel: String {
        (eye.isFlipped ? zone.mirrored : zone).rawValue
    }
}

/// Trains a personal gaze classifier on-device with Create ML Components:
/// Apple's ImageFeaturePrint (built into the OS, so it adds nothing to the
/// app size) followed by a logistic-regression classifier on the user's own
/// eye patches. Exported as a regular Core ML model, so it runs through the
/// same `GazeClassifier` as the bundled model.
enum PersonalGazeTrainer {
    struct Report: Sendable {
        let validationAccuracy: Double
        let sampleCount: Int
    }

    enum TrainingError: LocalizedError {
        case notEnoughSamples
        case missingZones([GazeZone])

        var errorDescription: String? {
            switch self {
            case .notEnoughSamples:
                "Not enough clear eye images were captured. Try again in brighter light."
            case let .missingZones(zones):
                "No eye images were captured for: \(zones.map(\.rawValue).joined(separator: ", "))."
            }
        }
    }

    static let minimumSamplesPerZone = 8

    static func train(on samples: [GazeTrainingSample]) async throws -> Report {
        let counts = Dictionary(grouping: samples, by: \.zone).mapValues(\.count)
        let missing = GazeZone.allCases.filter { (counts[$0] ?? 0) < minimumSamplesPerZone }
        guard missing.isEmpty else { throw TrainingError.missingZones(missing) }

        let examples = samples.map {
            AnnotatedFeature(feature: CIImage(cgImage: $0.eye.image), annotation: $0.canonicalLabel)
        }
        guard examples.count >= GazeZone.allCases.count * minimumSamplesPerZone else {
            throw TrainingError.notEnoughSamples
        }

        let (training, validation) = examples.randomSplit(by: 0.8)

        let estimator = ImageFeaturePrint(revision: 2)
            .appending(LogisticRegressionClassifier<Float, String>(labels: Set(GazeZone.allCases.map(\.rawValue))))

        let model = try await estimator.fitted(to: training)

        let predictions = try await model.applied(to: validation.map(\.feature))
        let predictedLabels = predictions.compactMap(\.mostLikelyLabel)
        let correct = zip(predictedLabels, validation.map(\.annotation)).filter { $0 == $1 }.count
        let accuracy = validation.isEmpty ? 0 : Double(correct) / Double(validation.count)

        try await persist(model)
        return Report(validationAccuracy: accuracy, sampleCount: samples.count)
    }

    /// Export → compile → move into Application Support, replacing any
    /// previous personal model.
    private static func persist(_ model: some Transformer) async throws {
        let fileManager = FileManager.default
        let workDirectory = fileManager.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: workDirectory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: workDirectory) }

        let exportedURL = workDirectory.appending(path: "PersonalGazeClassifier.mlpackage")
        try model.export(to: exportedURL)
        let compiledURL = try await MLModel.compileModel(at: exportedURL)

        let destination = GazeModelStore.personalModelURL
        try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fileManager.fileExists(atPath: destination.path(percentEncoded: false)) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: compiledURL)
        } else {
            try fileManager.moveItem(at: compiledURL, to: destination)
        }
    }
}
