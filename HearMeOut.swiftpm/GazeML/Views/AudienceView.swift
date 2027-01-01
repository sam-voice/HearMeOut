//  HearMeOut — the practice audience
//

import SwiftUI

/// The room the user is practising in front of, at the current rung of the
/// exposure ladder: nobody, one listener, a small panel, or an audience whose
/// attention wanders.
///
/// Graded exposure is the part of virtual-reality exposure therapy that
/// actually does the work — meeting a slightly harder audience than last time
/// and finding out it was survivable. The faces get this job instead of a
/// camera preview, because watching yourself on screen is its own distraction.
struct AudienceView: View {
    let level: ExposureLevel
    /// Colour from the live gaze feedback.
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let factors = scaleFactors
            let totalSpacing = spacing * CGFloat(max(level.faceCount - 1, 0))
            // Shrink the row to fit rather than letting it run off the
            // screen: five faces don't fit at one-listener size.
            let base = min(maxFaceSize, (proxy.size.width - totalSpacing) / factors.reduce(0, +))

            HStack(alignment: .center, spacing: spacing) {
                ForEach(0 ..< level.faceCount, id: \.self) { index in
                    let size = max(base * factors[index], 1)
                    face(at: index)
                        .frame(width: size, height: size)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: maxFaceSize)
        .accessibilityElement()
        .accessibilityLabel(level.title)
        .accessibilityValue(level.subtitle)
    }

    @ViewBuilder
    private func face(at index: Int) -> some View {
        if level.reacts {
            DriftingFace(tint: tint, seed: index)
        } else {
            SmileFaceView(tint: tint, expression: level.isAttentive ? .attentive : .resting)
        }
    }

    /// The middle of the row is nearest, so it's biggest.
    private var scaleFactors: [CGFloat] {
        let middle = Double(level.faceCount - 1) / 2
        return (0 ..< level.faceCount).map { index in
            CGFloat(1 - abs(Double(index) - middle) * 0.16)
        }
    }

    /// How tall the row is allowed to get, before fitting to the width.
    private var maxFaceSize: CGFloat {
        switch level.faceCount {
        case 1: 200
        case 2, 3: 150
        default: 116
        }
    }

    private var spacing: CGFloat {
        level.faceCount > 3 ? 8 : 16
    }
}

/// A face that looks away now and then, on its own schedule, so the room
/// never drifts in unison. This is the rung the user has to earn: a real
/// audience doesn't hold your gaze the whole time, and learning not to read
/// that as rejection is the point of the exercise.
private struct DriftingFace: View {
    let tint: Color
    /// Staggers this face against its neighbours.
    let seed: Int

    @State private var isDistracted = false

    var body: some View {
        SmileFaceView(tint: tint, expression: isDistracted ? .distracted : .attentive)
            .task(id: seed) {
                // Start offset so the faces don't move together.
                try? await Task.sleep(for: .seconds(Double(seed) * 0.9))
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(attentiveSeconds))
                    guard !Task.isCancelled else { return }
                    isDistracted = true
                    try? await Task.sleep(for: .seconds(distractedSeconds))
                    guard !Task.isCancelled else { return }
                    isDistracted = false
                }
            }
    }

    private var attentiveSeconds: Double { Double.random(in: 3.5 ... 7) }
    private var distractedSeconds: Double { Double.random(in: 1.2 ... 2.4) }
}

#Preview {
    ZStack {
        Color(hex: "#101B3A").ignoresSafeArea()
        VStack(spacing: 24) {
            ForEach(ExposureLevel.allCases) { level in
                AudienceView(level: level, tint: .green)
            }
        }
        .padding(.horizontal, 24)
    }
}
