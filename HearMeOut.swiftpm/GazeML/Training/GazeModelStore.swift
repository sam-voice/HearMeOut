//  HearMeOut — Core ML gaze pipeline
//

import Foundation

/// Finds the gaze model to use: the user's personal model if they've trained
/// one, otherwise the bundled MPIIGaze model.
enum GazeModelStore {
    /// Name of the precompiled model in `Resources/` (see `MLTraining/README.md`).
    /// App packages can't compile `.mlmodel` files at build time, so it ships
    /// already compiled as `.mlmodelc`.
    static let bundledModelName = "GazeZoneClassifier"

    static var personalModelURL: URL {
        URL.applicationSupportDirectory.appending(path: "PersonalGazeClassifier.mlmodelc", directoryHint: .isDirectory)
    }

    static var hasPersonalModel: Bool {
        FileManager.default.fileExists(atPath: personalModelURL.path(percentEncoded: false))
    }

    /// Searches the main bundle and any resource bundles inside it, since a
    /// Swift package app puts its resources in `<App>_<Target>.bundle`.
    static var bundledModelURL: URL? {
        if let url = Bundle.main.url(forResource: bundledModelName, withExtension: "mlmodelc") {
            return url
        }
        let resourceBundles = Bundle.main.urls(forResourcesWithExtension: "bundle", subdirectory: nil) ?? []
        for bundleURL in resourceBundles {
            if let url = Bundle(url: bundleURL)?.url(forResource: bundledModelName, withExtension: "mlmodelc") {
                return url
            }
        }
        return nil
    }

    /// The best available classifier, or nil if there's none yet — in which
    /// case the user has to personalize before gaze tracking can run.
    static func loadBestClassifier() -> GazeClassifier? {
        if hasPersonalModel, let personal = try? GazeClassifier(compiledModelURL: personalModelURL, source: .personal) {
            return personal
        }
        if let url = bundledModelURL, let bundled = try? GazeClassifier(compiledModelURL: url, source: .bundled) {
            return bundled
        }
        return nil
    }

    static func deletePersonalModel() throws {
        guard hasPersonalModel else { return }
        try FileManager.default.removeItem(at: personalModelURL)
    }
}
