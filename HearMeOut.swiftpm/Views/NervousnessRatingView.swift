//  HearMeOut — how does this feel?
//

import SwiftUI

/// Two taps, before and after: "how nervous do you feel right now?"
///
/// This is the measure exposure work is actually judged on. A gaze
/// percentage can't tell the user the thing they came for — whether this is
/// getting easier — and the drop from before to after is the number most
/// worth watching across sessions.
struct NervousnessRatingView: View {
    let title: String
    let rating: Int?
    let onSelect: (Int) -> Void

    static let range = 1 ... 5

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)

            HStack(spacing: 10) {
                ForEach(Self.range, id: \.self) { value in
                    Button { onSelect(value) } label: {
                        VStack(spacing: 4) {
                            Image(systemName: icon(for: value))
                                .font(.title3)
                            Text("\(value)")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .glassEffect(
                            .clear.tint(.white.opacity(rating == value ? 0.35 : 0.08)).interactive(),
                            in: .rect(cornerRadius: 16)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label(for: value))
                    .accessibilityAddTraits(rating == value ? [.isSelected] : [])
                }
            }

            HStack {
                Text("Calm")
                Spacer()
                Text("Very nervous")
            }
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.6))
        }
        .padding(18)
        .glassEffect(.clear, in: .rect(cornerRadius: 22))
    }

    private func icon(for value: Int) -> String {
        switch value {
        case 1: "face.smiling"
        case 2: "face.smiling.inverse"
        case 3: "minus.circle"
        case 4: "exclamationmark.circle"
        default: "exclamationmark.triangle"
        }
    }

    private func label(for value: Int) -> String {
        switch value {
        case 1: "1, calm"
        case 5: "5, very nervous"
        default: "\(value)"
        }
    }
}

#Preview {
    ZStack {
        Color(hex: "#101B3A").ignoresSafeArea()
        NervousnessRatingView(title: "How nervous do you feel?", rating: 3) { _ in }
            .padding(24)
    }
}
