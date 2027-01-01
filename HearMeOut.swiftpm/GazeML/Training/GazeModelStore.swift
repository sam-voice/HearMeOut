//  HearMeOut — Core ML gaze pipeline
//

import Foundation

/// Where the personal gaze model lives on disk.
///
/// No model ships with the app (see `MLTraining/README.md`), so there's
/// nothing to classify with until the user runs personalization.
enum GazeModelStore {
    static var personalModelURL: URL {
        URL.applicationSupportDirectory.appending(path: "PersonalGazeClassifier.mlmodelc", directoryHint: .isDirectory)
    }

    /// The user's trained classifier, or nil if they haven't trained one yet.
    static func loadClassifier() -> GazeClassifier? {
        guard FileManager.default.fileExists(atPath: personalModelURL.path(percentEncoded: false)) else {
            return nil
        }
        return try? GazeClassifier(compiledModelURL: personalModelURL)
    }
}
