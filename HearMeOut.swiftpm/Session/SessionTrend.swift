//  HearMeOut — am I getting better?
//

import Foundation

/// One metric from the latest session, next to how it compares with the
/// user's recent average for the same mode.
struct MetricTrend: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let valueText: String
    /// Signed so positive always means "better than my recent average",
    /// whichever direction the raw number moved. Nil when there's no history
    /// to compare against.
    let improvement: Double?
    let changeText: String?

    var isImproved: Bool? {
        guard let improvement, abs(improvement) > 0.001 else { return nil }
        return improvement > 0
    }
}

enum SessionTrend {
    /// How many past sessions the average is taken over.
    static let window = 5

    static func make(latest: SessionRecord, previous: [SessionRecord]) -> [MetricTrend] {
        let history = Array(previous.prefix(window))
        var trends: [MetricTrend] = []

        if let ratio = latest.eyeContactRatio {
            // "Better" means closer to the middle of the natural band, in
            // either direction — more is not better past the top of it.
            let target = GazeTargetBand.speaking.midpoint
            trends.append(make(
                id: "eye-contact",
                title: "Eye contact",
                value: ratio,
                past: average(history.compactMap(\.eyeContactRatio)),
                format: { $0.formatted(.percent.precision(.fractionLength(0))) },
                better: .closerTo(target)
            ))
        }

        if let look = latest.meanLookSeconds {
            trends.append(make(
                id: "look-length",
                title: "Average look",
                value: look,
                past: average(history.compactMap(\.meanLookSeconds)),
                format: { "\($0.formatted(.number.precision(.fractionLength(1)))) s" },
                better: .closerTo(GazeLookDuration.ideal)
            ))
        }

        if let wpm = latest.wordsPerMinute {
            let target = (SpeechPace.lower + SpeechPace.upper) / 2
            trends.append(make(
                id: "pace",
                title: "Pace",
                value: wpm,
                past: average(history.compactMap(\.wordsPerMinute)),
                format: { "\($0.rounded().formatted(.number.precision(.fractionLength(0)))) wpm" },
                better: .closerTo(target)
            ))
        }

        if let fillers = latest.fillersPerMinute {
            trends.append(make(
                id: "fillers",
                title: "Fillers",
                value: fillers,
                past: average(history.compactMap(\.fillersPerMinute)),
                format: { "\($0.formatted(.number.precision(.fractionLength(1))))/min" },
                better: .lower
            ))
        }

        if let accuracy = latest.readingAccuracy {
            trends.append(make(
                id: "accuracy",
                title: "Accuracy",
                value: accuracy,
                past: average(history.compactMap(\.readingAccuracy)),
                format: { $0.formatted(.percent.precision(.fractionLength(0))) },
                better: .higher
            ))
        }

        if let drop = latest.nervousnessDrop {
            trends.append(make(
                id: "calm",
                title: "Calmer by",
                value: Double(drop),
                past: average(history.compactMap { $0.nervousnessDrop.map(Double.init) }),
                format: { "\($0.formatted(.number.precision(.fractionLength(0)))) pts" },
                better: .higher
            ))
        }

        return trends
    }

    /// Which way a metric has to move to count as progress.
    private enum Direction {
        case higher
        case lower
        /// Neither end is good — the middle is.
        case closerTo(Double)

        /// Positive when `value` is better than `past`.
        func improvement(value: Double, past: Double) -> Double {
            switch self {
            case .higher: value - past
            case .lower: past - value
            case let .closerTo(target): abs(past - target) - abs(value - target)
            }
        }
    }

    private static func make(
        id: String,
        title: String,
        value: Double,
        past: Double?,
        format: (Double) -> String,
        better: Direction
    ) -> MetricTrend {
        guard let past else {
            return MetricTrend(id: id, title: title, valueText: format(value), improvement: nil, changeText: nil)
        }
        let delta = value - past
        let sign = delta >= 0 ? "+" : "−"
        return MetricTrend(
            id: id,
            title: title,
            valueText: format(value),
            improvement: better.improvement(value: value, past: past),
            changeText: "\(sign)\(format(abs(delta))) vs. recent"
        )
    }

    private static func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }
}
