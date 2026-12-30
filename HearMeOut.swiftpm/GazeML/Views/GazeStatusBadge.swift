//  HearMeOut — Core ML gaze pipeline
//

import SwiftUI

/// Text + color describing a `GazeSession.Status`. `onScreenMessage` lets
/// each mode phrase "looking at the screen" its own way.
struct GazeStatusPresentation {
    let text: String
    let systemImage: String
    let color: Color

    init(status: GazeSession.Status, onScreenMessage: String) {
        switch status {
        case .idle, .starting:
            (text, systemImage, color) = ("Starting camera…", "camera", .gray)
        case let .cameraUnavailable(message):
            (text, systemImage, color) = (message, "video.slash", .orange)
        case .needsPersonalization:
            (text, systemImage, color) = ("Tune gaze tracking to your eyes", "eye.trianglebadge.exclamationmark", .blue)
        case .noFace:
            (text, systemImage, color) = ("Move your face into the camera", "face.dashed", .orange)
        case let .tracking(zone, _):
            if zone.isOnScreen {
                (text, systemImage, color) = (onScreenMessage, "eye", .green)
            } else {
                (text, systemImage, color) = ("Looking \(zone.rawValue)", Self.arrow(for: zone), .red)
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
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.clear.tint(presentation.color.opacity(0.45)), in: .capsule)
            .animation(.easeInOut(duration: 0.2), value: presentation.text)
    }
}
