//  HearMeOut — what the microphone heard
//

import Foundation

/// One recognized word with the time it was spoken. Speech recognition hands
/// these back alongside the transcript, which is what makes pace and pauses
/// measurable without timing anything ourselves.
struct SpeechSegment: Equatable, Sendable {
    let text: String
    let start: TimeInterval
    let duration: TimeInterval

    var end: TimeInterval { start + duration }
}

/// Pace in one short window of the session. A single session average hides
/// the rush: an analysis of 25 well-known speeches found a median of 130 wpm
/// but a ~43 wpm swing between the slowest and fastest passages. Variation is
/// the skill; a flat pace sounds read aloud.
struct PaceSample: Equatable, Sendable, Identifiable {
    let id: Int
    let start: TimeInterval
    let wordsPerMinute: Double
}

/// The pace an audience follows most easily. Presentation guidance converges
/// on 120-150 wpm — slower than ordinary conversation. Comprehension starts
/// to suffer past ~160 and falls off sharply past 200; under ~100 the
/// audience disengages.
enum SpeechPace {
    static let lower: Double = 120
    static let upper: Double = 150
    /// Outside the target band but not worth nagging about.
    static let tolerantLower: Double = 100
    static let tolerantUpper: Double = 165

    static func verdict(for wpm: Double) -> PaceVerdict {
        if wpm < tolerantLower { return .tooSlow }
        if wpm > tolerantUpper { return .tooFast }
        return .good
    }
}

enum PaceVerdict: Equatable, Sendable {
    case tooSlow
    case good
    case tooFast
}

/// Words people say while they think. `like`, `actually` and friends are real
/// words too, so this over-counts a little by design — the number is only
/// ever shown as a rate to compare against your own past sessions.
enum FillerWords {
    static let single: Set<String> = [
        "um", "uh", "erm", "er", "ah", "eh", "hmm", "mm", "mmm",
        "like", "basically", "actually", "literally", "honestly", "obviously",
    ]

    /// Two-word fillers, matched on consecutive words.
    static let pairs: Set<String> = [
        "you know", "i mean", "sort of", "kind of", "or something",
    ]
}

struct SpeechMetrics: Equatable, Sendable {
    var wordCount = 0
    /// Wall-clock length of the session.
    var elapsedSeconds: TimeInterval = 0
    /// Time actually spent making words, with the gaps taken out.
    var articulationSeconds: TimeInterval = 0
    var fillerCount = 0
    /// Which fillers, so the tip can name the one the user leans on.
    var fillerCounts: [String: Int] = [:]
    var pauseCount = 0
    var longestPauseSeconds: TimeInterval = 0
    var pace: [PaceSample] = []

    /// Speaking rate: words over the whole session, pauses included. This is
    /// the number presentation advice is written about.
    var wordsPerMinute: Double {
        elapsedSeconds > 0 ? Double(wordCount) / (elapsedSeconds / 60) : 0
    }

    /// Articulation rate: the same words over speaking time only. Conflating
    /// the two is the usual mistake — a thoughtful speaker with long pauses
    /// has a low speaking rate and a perfectly normal articulation rate.
    var articulationRate: Double {
        articulationSeconds > 0 ? Double(wordCount) / (articulationSeconds / 60) : 0
    }

    var fillersPerMinute: Double {
        elapsedSeconds > 0 ? Double(fillerCount) / (elapsedSeconds / 60) : 0
    }

    var pausesPerMinute: Double {
        elapsedSeconds > 0 ? Double(pauseCount) / (elapsedSeconds / 60) : 0
    }

    /// Seconds of speech between pauses, on average. Good speakers land near
    /// one pause every four seconds or so.
    var secondsBetweenPauses: TimeInterval {
        pauseCount > 0 ? elapsedSeconds / Double(pauseCount) : elapsedSeconds
    }

    /// The gap between the slowest and fastest stretch. Near zero means a
    /// monotone delivery even if the average looks healthy.
    var paceSwing: Double {
        let rates = pace.map(\.wordsPerMinute).filter { $0 > 0 }
        guard let low = rates.min(), let high = rates.max() else { return 0 }
        return high - low
    }

    var mostUsedFiller: String? {
        fillerCounts.max { $0.value < $1.value }?.key
    }

    var paceVerdict: PaceVerdict { SpeechPace.verdict(for: wordsPerMinute) }

    var hasEnoughData: Bool { wordCount >= 15 && elapsedSeconds > 5 }
}

/// Turns timed segments into `SpeechMetrics`.
enum SpeechMetricsBuilder {
    /// A gap this long between words counts as a pause rather than the
    /// ordinary space between them.
    static let pauseThreshold: TimeInterval = 0.5
    /// Width of one pace window.
    static let paceWindow: TimeInterval = 10

    static func metrics(segments: [SpeechSegment], elapsedSeconds: TimeInterval) -> SpeechMetrics {
        var metrics = SpeechMetrics()
        metrics.elapsedSeconds = max(elapsedSeconds, segments.last?.end ?? 0)

        let words = segments.map { normalize($0.text) }
        metrics.wordCount = segments.count

        for (index, segment) in segments.enumerated() {
            metrics.articulationSeconds += segment.duration

            // Fillers: the word on its own, or the pair it starts.
            let word = words[index]
            if FillerWords.single.contains(word) {
                metrics.fillerCount += 1
                metrics.fillerCounts[word, default: 0] += 1
            } else if index + 1 < words.count {
                let pair = "\(word) \(words[index + 1])"
                if FillerWords.pairs.contains(pair) {
                    metrics.fillerCount += 1
                    metrics.fillerCounts[pair, default: 0] += 1
                }
            }

            // Pauses: the silence before this word.
            if index > 0 {
                let gap = segment.start - segments[index - 1].end
                if gap >= pauseThreshold {
                    metrics.pauseCount += 1
                    metrics.longestPauseSeconds = max(metrics.longestPauseSeconds, gap)
                }
            }
        }

        metrics.pace = paceSamples(segments: segments, elapsedSeconds: metrics.elapsedSeconds)
        return metrics
    }

    /// Words per minute in each `paceWindow`, so the UI can show how the
    /// pace moved instead of one flattened average.
    private static func paceSamples(segments: [SpeechSegment], elapsedSeconds: TimeInterval) -> [PaceSample] {
        guard elapsedSeconds > 0, !segments.isEmpty else { return [] }
        let windowCount = max(Int(ceil(elapsedSeconds / paceWindow)), 1)
        var counts = Array(repeating: 0, count: windowCount)

        for segment in segments {
            let index = min(Int(segment.start / paceWindow), windowCount - 1)
            counts[index] += 1
        }

        return counts.enumerated().map { index, count in
            let start = Double(index) * paceWindow
            // The last window is usually a partial one; scale by how much of
            // it actually happened so it isn't reported as a sudden slowdown.
            let span = min(paceWindow, max(elapsedSeconds - start, 0.5))
            return PaceSample(id: index, start: start, wordsPerMinute: Double(count) / (span / 60))
        }
    }

    private static func normalize(_ word: String) -> String {
        word.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "'" }
    }
}
