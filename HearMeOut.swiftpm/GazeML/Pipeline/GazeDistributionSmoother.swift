//  HearMeOut — Core ML gaze pipeline
//

import Foundation

/// Turns noisy per-frame classifier output into a steady zone.
///
/// - Exponential moving average over the probability vectors, so one bad
///   frame (a blink, motion blur) can't flip the result.
/// - Hysteresis: a new zone must beat the current one by `switchMargin`
///   before the answer changes, so the UI doesn't flicker on borderline gaze.
struct GazeDistributionSmoother {
    /// Roughly how many seconds of history influence the average.
    var timeConstant: TimeInterval = 0.25
    var switchMargin: Double = 0.15
    /// Treat a longer gap (face lost, app paused) as a fresh start.
    var maxGap: TimeInterval = 1.0

    private(set) var distribution: GazeDistribution = [:]
    private(set) var zone: GazeZone?
    private var lastUpdate: TimeInterval?

    mutating func update(with sample: GazeDistribution, at timestamp: TimeInterval) -> (zone: GazeZone, confidence: Double)? {
        defer { lastUpdate = timestamp }

        if let lastUpdate, timestamp - lastUpdate > 0, timestamp - lastUpdate < maxGap {
            let alpha = 1 - exp(-(timestamp - lastUpdate) / timeConstant)
            for zone in GazeZone.allCases {
                let previous = distribution[zone] ?? 0
                distribution[zone] = previous + ((sample[zone] ?? 0) - previous) * alpha
            }
        } else {
            distribution = sample
            zone = nil
        }

        guard let best = distribution.mostLikely else { return nil }

        if let current = zone, current != best.zone {
            let currentProbability = distribution[current] ?? 0
            if best.probability - currentProbability < switchMargin {
                return (current, currentProbability)
            }
        }
        zone = best.zone
        return (best.zone, best.probability)
    }

    mutating func reset() {
        distribution = [:]
        zone = nil
        lastUpdate = nil
    }
}
