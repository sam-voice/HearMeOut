//  HearMeOut — gaze feedback
//

import SwiftUI

/// Text, icon and color describing the live gaze state. `onScreenMessage`
/// lets each mode phrase "looking at the screen" its own way.
///
/// Note what this deliberately doesn't do: flash a warning the instant the
/// eyes move. Looking away while you think is normal and useful, so a glance
/// away reads as neutral, and only a sustained break changes the message.
struct GazeStatusPresentation: Equatable {
    let text: String
    let systemImage: String
    let color: Color

    init(state: GazeState, onScreenMessage: String) {
        switch state.status {
        case .idle, .starting:
            (text, systemImage, color) = ("Starting camera…", "camera", .gray)
        case let .unavailable(message):
            (text, systemImage, color) = (message, "video.slash", .orange)
        case .needsPersonalization:
            (text, systemImage, color) = ("Tune gaze tracking to your eyes", "eye.trianglebadge.exclamationmark", .blue)
        case .noFace:
            (text, systemImage, color) = ("Move your face into the camera", "face.dashed", .orange)
        case let .tracking(zone, _):
            if state.isEngaged {
                // Includes short glances away: the look hasn't broken yet.
                (text, systemImage, color) = (onScreenMessage, "eye", .green)
            } else {
                (text, systemImage, color) = (
                    "Take your time — look back when you're ready",
                    Self.arrow(for: zone),
                    .blue
                )
            }
        }
    }

    private static func arrow(for zone: GazeZone) -> String {
        switch zone {
        case .left: "arrow.left"
        case .right: "arrow.right"
        case .up: "arrow.up"
        case .down: "arrow.down"
        case .center: "eye"
        }
    }
}

struct GazeStatusBadge: View {
    let presentation: GazeStatusPresentation

    var body: some View {
        Label(presentation.text, systemImage: presentation.systemImage)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.clear.tint(presentation.color.opacity(0.45)), in: .capsule)
            .animation(.easeInOut(duration: 0.2), value: presentation.text)
    }
}
