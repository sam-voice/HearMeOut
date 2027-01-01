//  HearMeOut — Core ML gaze pipeline
//

import Foundation

/// What the gaze pipeline currently knows about the user.
enum GazeStatus: Equatable, Sendable {
    case idle
    case starting
    /// The camera can't be used; the text explains why.
    case unavailable(String)
    /// No gaze model yet — the user has to run personalization.
    case needsPersonalization
    case noFace
    case tracking(GazeZone, confidence: Double)

    var zone: GazeZone? {
        if case let .tracking(zone, _) = self { return zone }
        return nil
    }

    var isLookingAtScreen: Bool {
        zone?.isOnScreen ?? false
    }
}

/// The gaze session's whole observable state. Every mode embeds this in its
/// own state rather than reaching into the session.
struct GazeState: Equatable, Sendable {
    var status: GazeStatus = .idle
    var metrics = GazeMetrics()
    /// True while the user is in a look, including short thinking glances
    /// away. Feedback follows this rather than the raw zone, so a normal
    /// glance sideways doesn't make the UI flash.
    var isEngaged = false
    /// Whether the microphone currently hears the user talking.
    var isSpeaking = false

    var eyesOnScreenRatio: Double { metrics.eyesOnScreenRatio }

    /// False until there's enough tracked time for the numbers to mean
    /// anything.
    var hasStatistics: Bool { metrics.hasEnoughData }

    var isLookingAtScreen: Bool {
        status.isLookingAtScreen
    }
}
