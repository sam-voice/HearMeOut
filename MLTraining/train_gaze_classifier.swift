// Trains the bundled gaze model with Apple's Create ML framework (macOS).
//
// Usage:
//   swift train_gaze_classifier.swift <dataset dir with train/ and test/> <output .mlmodel>
//
// Then compile it for the app package (which can't compile .mlmodel itself):
//   xcrun coremlcompiler compile GazeZoneClassifier.mlmodel ../HearMeOut.swiftpm/Resources/

import CreateML
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    print("usage: swift train_gaze_classifier.swift <dataset dir> <output.mlmodel>")
    exit(1)
}

let dataset = URL(filePath: arguments[1], directoryHint: .isDirectory)
let output = URL(filePath: arguments[2])

// Scene Print v2 is part of the OS, so the exported model only stores the
// small classifier on top — it stays well under 1 MB.
// No flip augmentation: flipping an eye swaps left/right, which would
// corrupt the labels. Exposure/blur/noise mimic real front-camera frames.
let parameters = MLImageClassifier.ModelParameters(
    validation: .split(strategy: .automatic),
    maxIterations: 60,
    augmentation: [.exposure, .blur, .noise],
    algorithm: .transferLearning(featureExtractor: .scenePrint(revision: 2), classifier: .logisticRegressor)
)

print("Training on \(dataset.appending(path: "train").path())…")
let start = Date()
let classifier = try MLImageClassifier(
    trainingData: .labeledDirectories(at: dataset.appending(path: "train", directoryHint: .isDirectory)),
    parameters: parameters
)
print("Trained in \(Int(Date().timeIntervalSince(start)))s")
print("Training accuracy:   \(1 - classifier.trainingMetrics.classificationError)")
print("Validation accuracy: \(1 - classifier.validationMetrics.classificationError)")

let test = classifier.evaluation(on: .labeledDirectories(at: dataset.appending(path: "test", directoryHint: .isDirectory)))
print("Held-out participant accuracy: \(1 - test.classificationError)")
print(test.confusionDataFrame)

let metadata = MLModelMetadata(
    author: "HearMeOut",
    shortDescription: "Classifies a 60×36 eye patch into a gaze zone (center/left/right/up/down). Trained on MPIIGaze (CC BY-NC-SA 4.0).",
    version: "1.0"
)
try classifier.write(to: output, metadata: metadata)
print("Wrote \(output.path())")
