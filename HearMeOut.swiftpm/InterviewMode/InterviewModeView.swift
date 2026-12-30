//  HearMeOut — Interview Mode
//

import SwiftUI

/// Full-screen camera with live eye-contact feedback from the Core ML gaze
/// pipeline. Replaces the old UIKit `ViewController` + dot calibration.
struct InterviewModeView: View {
    @State private var gaze = GazeSession()
    @State private var isPersonalizing = false

    @Environment(\.dismiss) private var dismiss

    private var presentation: GazeStatusPresentation {
        GazeStatusPresentation(status: gaze.status, onScreenMessage: "Eye contact")
    }

    var body: some View {
        ZStack {
            CameraPreview(session: gaze.camera.session)
                .ignoresSafeArea()

            RoundedRectangle(cornerRadius: 28)
                .strokeBorder(presentation.color, lineWidth: 7)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.2), value: presentation.text)

            VStack {
                HStack {
                    circleButton("chevron.left", label: "Back") { dismiss() }
                    Spacer()
                    GazeStatusBadge(presentation: presentation)
                    Spacer()
                    circleButton("eye", label: "Tune to my eyes") { isPersonalizing = true }
                }

                Spacer()

                if gaze.trackedSeconds > 1 {
                    Text("Eye contact \(gaze.eyesOnScreenRatio.formatted(.percent.precision(.fractionLength(0))))")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .glassEffect(.clear, in: .capsule)
                }
            }
            .padding()
        }
        .navigationBarBackButtonHidden()
        .task { await gaze.start() }
        .onDisappear { gaze.stop() }
        .onChange(of: gaze.status) { _, status in
            if status == .needsPersonalization { isPersonalizing = true }
        }
        .fullScreenCover(isPresented: $isPersonalizing) {
            PersonalizationView(session: gaze) {
                isPersonalizing = false
                gaze.resetStatistics()
            }
        }
    }

    private func circleButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(label, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(.headline)
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .glassEffect(.clear, in: .circle)
    }
}
