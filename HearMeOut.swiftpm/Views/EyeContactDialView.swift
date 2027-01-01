//  HearMeOut — eye contact against its natural range
//

import SwiftUI

/// Eye contact as a position inside a band, not a score out of 100.
///
/// The old "Eye contact 92%" reading implied 100% was the goal. It isn't:
/// speakers hold a listener's eyes roughly 40% of the time while talking, and
/// unbroken staring is uncomfortable to be on the other end of. So the good
/// region is a stretch in the middle of the track, and both ends are marked.
struct EyeContactDialView: View {
    let ratio: Double
    let band: GazeTargetBand
    /// "While you were talking" / "While you were listening".
    let caption: String

    private var verdict: GazeVerdict { band.verdict(for: ratio) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(ratio.formatted(.percent.precision(.fractionLength(0))))
                    .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                Spacer()
                // Never colour alone: the icon and the word carry the verdict.
                Label(verdictText, systemImage: verdictIcon)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .glassEffect(.clear.tint(verdictColor.opacity(0.45)), in: .capsule)
            }
            .foregroundStyle(.white)

            track

            HStack {
                Text("Looking away")
                Spacer()
                Text("Natural \(percent(band.lower))–\(percent(band.upper))")
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text("Staring")
            }
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.6))

            Text(caption)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(18)
        .glassEffect(.clear, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Eye contact")
        .accessibilityValue("\(percent(ratio)). \(verdictText). Natural range \(percent(band.lower)) to \(percent(band.upper)).")
    }

    private var track: some View {
        GeometryReader { proxy in
            let width = proxy.size.width

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.14))

                // The good stretch, in the middle.
                Capsule()
                    .fill(.white.opacity(0.30))
                    .frame(width: max(width * (band.upper - band.lower), 2))
                    .offset(x: width * band.lower)

                Capsule()
                    .fill(Color(hex: "#6FE3C4"))
                    .frame(width: 4, height: 26)
                    .offset(x: min(max(width * band.position(of: ratio) - 2, 0), width - 4))
            }
            .frame(height: 14)
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: 28)
    }

    private var verdictText: String {
        switch verdict {
        case .tooLittle: "Too little"
        case .natural: "Natural"
        case .tooIntense: "Too intense"
        }
    }

    private var verdictIcon: String {
        switch verdict {
        case .tooLittle: "arrow.up.circle"
        case .natural: "checkmark.circle"
        case .tooIntense: "arrow.down.circle"
        }
    }

    private var verdictColor: Color {
        switch verdict {
        case .natural: .green
        case .tooLittle, .tooIntense: .orange
        }
    }

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }
}

#Preview {
    ZStack {
        Color(hex: "#101B3A").ignoresSafeArea()
        VStack(spacing: 16) {
            EyeContactDialView(ratio: 0.47, band: .speaking, caption: "While you were talking.")
            EyeContactDialView(ratio: 0.93, band: .speaking, caption: "While you were talking.")
            EyeContactDialView(ratio: 0.12, band: .speaking, caption: "While you were talking.")
        }
        .padding(24)
    }
}
