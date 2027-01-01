//  HearMeOut — pace over time
//

import SwiftUI

/// Words per minute across the session, against the band audiences follow
/// most easily.
///
/// The point of plotting it rather than printing an average: a session
/// average hides the rush. Someone who opens at 200 wpm and recovers can
/// average a perfectly healthy 140 and never find out about the opening.
///
/// One series, so no legend — the title names it. Only the fastest and
/// slowest windows are labelled; a number on every point would bury the
/// shape, which is the whole reason the chart exists.
struct PaceChartView: View {
    let samples: [PaceSample]

    /// The line. Chosen for contrast against the dark surface behind it.
    private let lineColor = Color(hex: "#6FE3C4")

    private var rates: [Double] { samples.map(\.wordsPerMinute) }

    /// Always includes the whole target band, so the band never sits off-screen
    /// and the user can see how far outside it they were.
    private var range: ClosedRange<Double> {
        let lower = min(rates.min() ?? SpeechPace.lower, SpeechPace.lower) - 15
        let upper = max(rates.max() ?? SpeechPace.upper, SpeechPace.upper) + 15
        return max(lower, 0) ... upper
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Pace over time")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text("Shaded band: \(Int(SpeechPace.lower))–\(Int(SpeechPace.upper)) wpm, where audiences follow best")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
            }

            if samples.count < 2 {
                Text("Too short to chart.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
            } else {
                chart
                    .frame(height: 96)
                    .accessibilityElement()
                    .accessibilityLabel("Pace over time, words per minute")
                    .accessibilityValue(accessibilitySummary)
            }
        }
        .padding(18)
        .glassEffect(.clear, in: .rect(cornerRadius: 22))
    }

    private var chart: some View {
        GeometryReader { proxy in
            let size = proxy.size

            ZStack(alignment: .topLeading) {
                targetBand(in: size)
                line(in: size)
                extremeLabels(in: size)
            }
        }
    }

    /// The good range, recessive: it's context, not data.
    private func targetBand(in size: CGSize) -> some View {
        let top = y(for: SpeechPace.upper, in: size)
        let bottom = y(for: SpeechPace.lower, in: size)
        return Rectangle()
            .fill(.white.opacity(0.10))
            .frame(height: max(bottom - top, 1))
            .overlay(alignment: .top) { divider }
            .overlay(alignment: .bottom) { divider }
            .offset(y: top)
    }

    private var divider: some View {
        Rectangle()
            .fill(.white.opacity(0.22))
            .frame(height: 1)
    }

    private func line(in size: CGSize) -> some View {
        Path { path in
            for (index, sample) in samples.enumerated() {
                let point = CGPoint(x: x(for: index, in: size), y: y(for: sample.wordsPerMinute, in: size))
                index == 0 ? path.move(to: point) : path.addLine(to: point)
            }
        }
        .stroke(lineColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    /// Direct labels on the two windows worth naming. Never a number on
    /// every point — the shape is the message.
    @ViewBuilder
    private func extremeLabels(in size: CGSize) -> some View {
        if let fastest = samples.max(by: { $0.wordsPerMinute < $1.wordsPerMinute }),
           let slowest = samples.min(by: { $0.wordsPerMinute < $1.wordsPerMinute }),
           fastest.id != slowest.id {
            marker(for: fastest, in: size, labelAbove: false)
            marker(for: slowest, in: size, labelAbove: true)
        }
    }

    /// The dot sits on the exact data point; only the label is nudged to stay
    /// inside the plot, so the two never drift apart.
    private func marker(for sample: PaceSample, in size: CGSize, labelAbove: Bool) -> some View {
        let point = CGPoint(x: x(for: sample.id, in: size), y: y(for: sample.wordsPerMinute, in: size))
        let above = labelAbove ? point.y > 20 : point.y < size.height - 20

        return ZStack {
            Circle()
                .fill(lineColor)
                // A surface ring keeps the dot readable where it crosses the
                // line or a band edge.
                .overlay(Circle().strokeBorder(Color(hex: "#101B3A"), lineWidth: 2))
                .frame(width: 9, height: 9)
                .position(point)

            Text("\(Int(sample.wordsPerMinute.rounded()))")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(.black.opacity(0.4), in: .rect(cornerRadius: 5))
                .fixedSize()
                .position(
                    x: min(max(point.x, 20), size.width - 20),
                    y: above ? point.y - 15 : point.y + 15
                )
        }
    }

    // MARK: - Scales

    /// Inset so the first and last points don't sit flush against the card
    /// edge, where the line reads as running off the chart.
    private static let horizontalInset: CGFloat = 14
    /// Headroom so an extreme point and its label aren't clipped.
    private static let verticalInset: CGFloat = 12

    private func x(for index: Int, in size: CGSize) -> CGFloat {
        let usable = max(size.width - Self.horizontalInset * 2, 1)
        guard samples.count > 1 else { return size.width / 2 }
        return Self.horizontalInset + usable * CGFloat(index) / CGFloat(samples.count - 1)
    }

    private func y(for value: Double, in size: CGSize) -> CGFloat {
        let span = range.upperBound - range.lowerBound
        let usable = max(size.height - Self.verticalInset * 2, 1)
        guard span > 0 else { return size.height / 2 }
        let fraction = (value - range.lowerBound) / span
        return Self.verticalInset + usable * (1 - fraction)
    }

    private var accessibilitySummary: String {
        let values = samples.map { "\(Int($0.wordsPerMinute.rounded()))" }.joined(separator: ", ")
        return "Target band \(Int(SpeechPace.lower)) to \(Int(SpeechPace.upper)). "
            + "Every \(Int(SpeechMetricsBuilder.paceWindow)) seconds: \(values)."
    }
}

#Preview {
    ZStack {
        Color(hex: "#101B3A").ignoresSafeArea()
        PaceChartView(samples: [
            PaceSample(id: 0, start: 0, wordsPerMinute: 186),
            PaceSample(id: 1, start: 10, wordsPerMinute: 171),
            PaceSample(id: 2, start: 20, wordsPerMinute: 148),
            PaceSample(id: 3, start: 30, wordsPerMinute: 132),
            PaceSample(id: 4, start: 40, wordsPerMinute: 139),
            PaceSample(id: 5, start: 50, wordsPerMinute: 118),
        ])
        .padding(24)
    }
}
