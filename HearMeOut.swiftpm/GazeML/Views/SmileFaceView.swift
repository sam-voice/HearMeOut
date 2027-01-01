//  HearMeOut — gaze feedback
//

import SwiftUI

/// A friendly face shown in place of a camera preview: the camera runs, but
/// the user never sees themselves. It breathes, blinks and smiles on a loop,
/// and takes its color from the current gaze feedback.
struct SmileFaceView: View {
    /// How engaged this face is. The exposure ladder uses it to go from a
    /// room where nobody is watching to an audience that doesn't always
    /// look back.
    enum Expression: Equatable {
        /// Eyes closed. Nobody is watching you yet.
        case resting
        /// Listening, and looking back.
        case attentive
        /// Looking somewhere else, the way a real audience does.
        case distracted
    }

    var tint: Color
    var expression: Expression = .attentive

    /// Drives the breathing scale; flipped once when the view appears.
    @State private var isBreathing = false

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)

            ZStack {
                Circle()
                    .fill(tint.opacity(0.28))
                    .overlay(Circle().strokeBorder(tint.opacity(0.85), lineWidth: size * 0.035))

                eyes(size: size)
                    .offset(y: -size * 0.13)

                smile(size: size)
                    .offset(y: size * 0.18)
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(isBreathing ? 1.04 : 0.97)
            .animation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true), value: isBreathing)
        }
        .onAppear { isBreathing = true }
        .animation(.easeInOut(duration: 0.3), value: tint)
        .animation(.easeInOut(duration: 0.45), value: expression)
        .accessibilityHidden(true)
    }

    /// Two dots that squash shut now and then. `phaseAnimator` keeps the
    /// blink on a loop without a timer: the long delay belongs to the
    /// "open" phase, so the eyes stay open between blinks.
    @ViewBuilder
    private func eyes(size: CGFloat) -> some View {
        let pair = HStack(spacing: size * 0.24) {
            eye(size: size)
            eye(size: size)
        }

        switch expression {
        case .resting:
            pair.scaleEffect(y: 0.12, anchor: .center)
        case .attentive:
            pair.phaseAnimator([false, true]) { content, isClosed in
                content.scaleEffect(y: isClosed ? 0.12 : 1, anchor: .center)
            } animation: { isClosed in
                isClosed ? .easeInOut(duration: 0.09) : .easeInOut(duration: 0.09).delay(2.6)
            }
        case .distracted:
            // Pupils slid to one side: present, but attention elsewhere.
            pair.offset(x: size * 0.07)
        }
    }

    private func eye(size: CGFloat) -> some View {
        Capsule()
            .fill(tint)
            .frame(width: size * 0.11, height: size * 0.15)
    }

    /// The smile deepens and relaxes on a loop.
    @ViewBuilder
    private func smile(size: CGFloat) -> some View {
        let stroke = SmileShape(curve: expression == .distracted ? 0.08 : 0.55)
            .stroke(tint, style: StrokeStyle(lineWidth: size * 0.055, lineCap: .round))
            .frame(width: size * 0.46, height: size * 0.22)

        if expression == .distracted {
            stroke
        } else {
            stroke.phaseAnimator([0.55, 1.0]) { content, curve in
                content.scaleEffect(y: curve, anchor: .top)
            } animation: { _ in
                .easeInOut(duration: 1.1)
            }
        }
    }
}

/// An upward arc: a quadratic curve from the left corner to the right one,
/// pulled down in the middle by `curve` (a fraction of the height).
private struct SmileShape: Shape {
    var curve: CGFloat

    var animatableData: CGFloat {
        get { curve }
        set { curve = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 2 * curve)
        )
        return path
    }
}

#Preview {
    ZStack {
        Color(hex: "#101B3A").ignoresSafeArea()
        SmileFaceView(tint: .green)
            .frame(width: 220, height: 220)
    }
}
