//  HearMeOut — what just happened
//

import SwiftUI

/// The post-session screen.
///
/// Feedback lands here rather than during the session on purpose: live
/// correction competes with the task itself, and the user can't act on it
/// until next time anyway. The top of this screen is one tip. Everything
/// below it is supporting evidence the user can ignore.
struct SessionSummaryView: View {
    let summary: SessionSummary
    let trends: [MetricTrend]
    let streak: Int
    let onRateAfter: (Int) -> Void
    let onDone: () -> Void

    private var tip: CoachingTip { CoachingTip.make(for: summary) }

    var body: some View {
        ZStack {
            background

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    tipCard

                    if let highlight = CoachingTip.highlight(for: summary), !tip.isPositive {
                        Label(highlight, systemImage: "hand.thumbsup")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassEffect(.clear, in: .rect(cornerRadius: 20))
                    }

                    if summary.scoresEyeContact, let gaze = summary.gaze {
                        EyeContactDialView(ratio: gaze.primaryRatio, band: gaze.band, caption: gazeCaption(gaze))
                        gazeShape(gaze)
                    }

                    if let speech = summary.speech, speech.hasEnoughData {
                        PaceChartView(samples: speech.pace)
                        speechTiles(speech)
                    }

                    if let accuracy = summary.readingAccuracy {
                        readingTiles(accuracy)
                    }

                    if !trends.isEmpty {
                        trendSection
                    }

                    NervousnessRatingView(
                        title: "How nervous do you feel now?",
                        rating: summary.nervousnessAfter,
                        onSelect: onRateAfter
                    )

                    if let drop = nervousnessDrop {
                        Label(drop, systemImage: "wind")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassEffect(.clear.tint(.green.opacity(0.35)), in: .rect(cornerRadius: 20))
                    }

                    doneButton
                }
                .padding(24)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationBarBackButtonHidden()
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(summary.mode.title)
                .font(.caption.weight(.bold))
                .tracking(1.3)
                .foregroundStyle(.white.opacity(0.7))
            Text("Nice work")
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
            HStack(spacing: 10) {
                Text(durationText)
                if streak > 1 {
                    Text("·")
                    Label("\(streak)-day streak", systemImage: "flame")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.7))
        }
    }

    /// The one thing to change. Deliberately the only advice on the screen.
    private var tipCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: tip.systemImage)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .glassEffect(.clear, in: .circle)

            VStack(alignment: .leading, spacing: 6) {
                Text(tip.isPositive ? "Nothing to fix" : "Try this next time")
                    .font(.caption.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(.white.opacity(0.7))
                Text(tip.headline)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text(tip.detail)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(
            .clear.tint((tip.isPositive ? Color.green : .purple).opacity(0.4)),
            in: .rect(cornerRadius: 24)
        )
    }

    /// The shape of the looks, which is what the ratio alone can't show.
    private func gazeShape(_ gaze: GazeMetrics) -> some View {
        tileRow([
            Tile(
                title: "Average look",
                value: "\(gaze.meanLookSeconds.formatted(.number.precision(.fractionLength(1)))) s",
                note: "~3 s is comfortable"
            ),
            Tile(
                title: "Returns",
                value: "\(gaze.returnsPerMinute.rounded().formatted(.number.precision(.fractionLength(0))))/min",
                note: "times you looked back"
            ),
            Tile(
                title: "Eyes went",
                value: gaze.dominantAversion.map { $0.zone.rawValue.capitalized } ?? "Evenly",
                note: gaze.dominantAversion == nil ? "no single direction" : "when you looked away"
            ),
        ])
    }

    private func speechTiles(_ speech: SpeechMetrics) -> some View {
        tileRow([
            Tile(
                title: "Pace",
                value: "\(speech.wordsPerMinute.rounded().formatted(.number.precision(.fractionLength(0))))",
                note: "wpm, target 120–150"
            ),
            Tile(
                title: "Fillers",
                value: speech.fillersPerMinute.formatted(.number.precision(.fractionLength(1))),
                note: speech.mostUsedFiller.map { "per min, mostly “\($0)”" } ?? "per minute"
            ),
            Tile(
                title: "Pauses",
                value: "\(speech.pauseCount)",
                note: "one every \(speech.secondsBetweenPauses.formatted(.number.precision(.fractionLength(0)))) s"
            ),
        ])
    }

    private func readingTiles(_ accuracy: Double) -> some View {
        tileRow([
            Tile(
                title: "Accuracy",
                value: accuracy.formatted(.percent.precision(.fractionLength(0))),
                note: "of the passage matched"
            ),
            Tile(
                title: "Words read",
                value: "\(summary.wordsRead ?? 0)",
                note: "of \(summary.passageWordCount ?? 0)"
            ),
        ])
    }

    private var trendSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Against your recent sessions")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)

            ForEach(trends) { trend in
                HStack {
                    Text(trend.title)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                    Spacer()
                    Text(trend.valueText)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                    if let isImproved = trend.isImproved, let change = trend.changeText {
                        Label(change, systemImage: isImproved ? "arrow.up.right" : "arrow.down.right")
                            .font(.caption2.weight(.medium))
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(.white.opacity(0.75))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .glassEffect(
                                .clear.tint((isImproved ? Color.green : Color.orange).opacity(0.4)),
                                in: .capsule
                            )
                    } else {
                        Text("first time")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.clear, in: .rect(cornerRadius: 22))
    }

    private var doneButton: some View {
        Button(action: onDone) {
            Text("Done")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 56)
                .glassEffect(.clear.tint(.purple.opacity(0.5)).interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    // MARK: - Helpers

    private struct Tile: Identifiable {
        let title: String
        let value: String
        let note: String
        var id: String { title }
    }

    private func tileRow(_ tiles: [Tile]) -> some View {
        HStack(spacing: 12) {
            ForEach(tiles) { tile in
                VStack(spacing: 4) {
                    Text(tile.value)
                        .font(.title3.bold().monospacedDigit())
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    Text(tile.title)
                        .font(.caption.weight(.semibold))
                    Text(tile.note)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .padding(.horizontal, 6)
                .glassEffect(.clear, in: .rect(cornerRadius: 18))
            }
        }
    }

    private func gazeCaption(_ gaze: GazeMetrics) -> String {
        gaze.speakingSeconds > gaze.trackedSeconds / 2
            ? "While you were talking. Brief glances away to think aren't counted."
            : "While you were listening. Brief glances away to think aren't counted."
    }

    private var durationText: String {
        let minutes = Int(summary.duration) / 60
        let seconds = Int(summary.duration) % 60
        return minutes > 0 ? "\(minutes) min \(seconds) s" : "\(seconds) s"
    }

    private var nervousnessDrop: String? {
        guard let before = summary.nervousnessBefore, let after = summary.nervousnessAfter else { return nil }
        let drop = before - after
        if drop > 0 { return "You went from \(before) to \(after). That's the exposure working." }
        if drop == 0 { return "You felt the same afterwards. That's normal early on — it shifts with repetition." }
        return "That one felt harder. Worth repeating the same level before moving up."
    }

    private var background: some View {
        LinearGradient(
            colors: [Color(hex: "#101B3A"), Color(hex: "#322B69"), Color(hex: "#135B75")],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}

#Preview {
    var gaze = GazeMetrics()
    gaze.trackedSeconds = 58
    gaze.onScreenSeconds = 27
    gaze.speakingSeconds = 44
    gaze.speakingOnScreenSeconds = 20
    gaze.lookCount = 16
    gaze.longestLookSeconds = 6.2
    gaze.breakCount = 15
    gaze.zoneSeconds = [.center: 27, .down: 18, .left: 9, .right: 4]

    var speech = SpeechMetrics()
    speech.wordCount = 168
    speech.elapsedSeconds = 58
    speech.articulationSeconds = 44
    speech.fillerCount = 9
    speech.fillerCounts = ["um": 6, "you know": 3]
    speech.pauseCount = 11
    speech.longestPauseSeconds = 2.4
    speech.pace = [
        PaceSample(id: 0, start: 0, wordsPerMinute: 186),
        PaceSample(id: 1, start: 10, wordsPerMinute: 171),
        PaceSample(id: 2, start: 20, wordsPerMinute: 148),
        PaceSample(id: 3, start: 30, wordsPerMinute: 132),
        PaceSample(id: 4, start: 40, wordsPerMinute: 139),
        PaceSample(id: 5, start: 50, wordsPerMinute: 118),
    ]

    var summary = SessionSummary(mode: .interview)
    summary.duration = 58
    summary.gaze = gaze
    summary.speech = speech
    summary.nervousnessBefore = 4
    summary.exposureLevel = .oneListener

    let trends = [
        MetricTrend(id: "eye-contact", title: "Eye contact", valueText: "45%", improvement: 0.08, changeText: "+12% vs. recent"),
        MetricTrend(id: "pace", title: "Pace", valueText: "174 wpm", improvement: -9, changeText: "+9 wpm vs. recent"),
        MetricTrend(id: "fillers", title: "Fillers", valueText: "9.3/min", improvement: nil, changeText: nil),
    ]

    return SessionSummaryView(
        summary: summary,
        trends: trends,
        streak: 3,
        onRateAfter: { _ in },
        onDone: {}
    )
}
