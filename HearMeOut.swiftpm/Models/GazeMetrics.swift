//  HearMeOut — how eye contact is scored
//

import Foundation

/// The share of time a speaker should be looking at their listener.
///
/// Natural conversational gaze is nowhere near 100%. Speakers look at the
/// listener roughly 40% of the time while they talk and 60-75% while they
/// listen (Argyle & Ingham), and averting the eyes while thinking is how
/// people free up attention to form an answer — gaze aversion runs ~83%
/// while thinking versus ~21% while simply speaking (Glenberg et al.).
/// Unbroken staring reads as aggressive, not confident.
///
/// So the app scores against a band with a good side in the middle, never
/// toward a maximum.
struct GazeTargetBand: Equatable, Sendable {
    let lower: Double
    let upper: Double

    /// While the user is talking.
    static let speaking = GazeTargetBand(lower: 0.40, upper: 0.60)
    /// While the user is quiet — listening to a question, or thinking.
    static let listening = GazeTargetBand(lower: 0.60, upper: 0.75)

    var midpoint: Double { (lower + upper) / 2 }

    func verdict(for ratio: Double) -> GazeVerdict {
        if ratio < lower { return .tooLittle }
        if ratio > upper { return .tooIntense }
        return .natural
    }

    /// Where `ratio` sits in the band, clamped to 0...1. Used to draw the
    /// marker on the dial.
    func position(of ratio: Double) -> Double {
        min(max(ratio, 0), 1)
    }
}

enum GazeVerdict: Equatable, Sendable {
    case tooLittle
    case natural
    case tooIntense

    var isGood: Bool { self == .natural }
}

/// How long one unbroken look should last. A comfortable single look in
/// conversation runs about 3.3 seconds; much shorter reads as darting,
/// much longer as staring.
enum GazeLookDuration {
    static let lower: TimeInterval = 2
    static let ideal: TimeInterval = 3.3
    static let upper: TimeInterval = 5
}

/// What the session measured. The ratio alone can't tell apart a speaker who
/// alternates naturally every few seconds from one who stares for half a
/// minute and then studies the floor for another half — both score 50%. The
/// episode counts below are what separates them.
struct GazeMetrics: Equatable, Sendable {
    /// Time the face was tracked, minus aversions short enough to be thinking.
    var trackedSeconds: TimeInterval = 0
    var onScreenSeconds: TimeInterval = 0
    /// The part of the above during which the user was talking.
    var speakingSeconds: TimeInterval = 0
    var speakingOnScreenSeconds: TimeInterval = 0
    /// Substantive (non-thinking) time spent looking each way.
    var zoneSeconds: [GazeZone: TimeInterval] = [:]
    /// Number of distinct looks toward the camera.
    var lookCount: Int = 0
    var longestLookSeconds: TimeInterval = 0
    /// Number of times a look was broken for longer than the grace window.
    var breakCount: Int = 0

    // MARK: - Ratios

    var eyesOnScreenRatio: Double {
        trackedSeconds > 0 ? onScreenSeconds / trackedSeconds : 0
    }

    var speakingRatio: Double {
        speakingSeconds > 0 ? speakingOnScreenSeconds / speakingSeconds : 0
    }

    var listeningSeconds: TimeInterval {
        max(trackedSeconds - speakingSeconds, 0)
    }

    var listeningRatio: Double {
        let quiet = listeningSeconds
        guard quiet > 0 else { return 0 }
        return max(onScreenSeconds - speakingOnScreenSeconds, 0) / quiet
    }

    // MARK: - Episode shape

    /// Average length of one unbroken look.
    var meanLookSeconds: TimeInterval {
        lookCount > 0 ? onScreenSeconds / Double(lookCount) : 0
    }

    /// How often the user comes back to the camera.
    var returnsPerMinute: Double {
        trackedSeconds > 0 ? Double(lookCount) / (trackedSeconds / 60) : 0
    }

    /// The direction the eyes go when they leave, if one clearly dominates.
    /// Looking *down* for long stretches is the classic nerves tell and
    /// deserves different advice from glancing sideways to think.
    var dominantAversion: (zone: GazeZone, seconds: TimeInterval)? {
        let away = zoneSeconds.filter { !$0.key.isOnScreen && $0.value > 0 }
        guard let best = away.max(by: { $0.value < $1.value }) else { return nil }
        let total = away.values.reduce(0, +)
        guard total > 0, best.value / total > 0.5 else { return nil }
        return (best.key, best.value)
    }

    /// Share of *all* tracked time spent looking down.
    var downRatio: Double {
        trackedSeconds > 0 ? (zoneSeconds[.down] ?? 0) / trackedSeconds : 0
    }

    // MARK: - Verdicts

    /// Scored against the speaking band when there's enough speech to judge,
    /// and the listening band otherwise.
    var band: GazeTargetBand {
        speakingSeconds > trackedSeconds / 2 ? .speaking : .listening
    }

    var primaryRatio: Double {
        speakingSeconds > trackedSeconds / 2 ? speakingRatio : eyesOnScreenRatio
    }

    var verdict: GazeVerdict {
        band.verdict(for: primaryRatio)
    }

    /// False until there's enough tracked time for any of this to mean
    /// anything.
    var hasEnoughData: Bool { trackedSeconds > 5 }
}

/// Turns the per-frame stream of zones into `GazeMetrics`.
///
/// The important rule lives here: a look doesn't end the instant the eyes
/// move. Aversions shorter than `graceWindow` are treated as thinking and
/// dropped from the statistics entirely — neither credit nor penalty —
/// because penalising them would train the user out of a normal, useful
/// habit.
struct GazeMetricsAccumulator {
    /// How long the eyes must stay away before it counts as breaking off.
    /// Speakers routinely start a turn looking away and return within about
    /// 700 ms, and a thinking glance runs a second or two.
    static let graceWindow: TimeInterval = 2.0

    private(set) var metrics = GazeMetrics()
    /// True while the user is in a look, including during a grace-window
    /// aversion. The UI uses this so the feedback doesn't flicker.
    private(set) var isEngaged = false

    private var currentLookSeconds: TimeInterval = 0
    /// Away time not yet known to be a real break.
    private var pending: [(zone: GazeZone, elapsed: TimeInterval, isSpeaking: Bool)] = []
    /// True once the current away spell has been counted as a break.
    private var hasCommittedBreak = false

    mutating func add(zone: GazeZone, elapsed: TimeInterval, isSpeaking: Bool) {
        guard elapsed > 0 else { return }

        if zone.isOnScreen {
            // Anything pending was a brief glance away: discard it.
            pending.removeAll()
            hasCommittedBreak = false
            if !isEngaged {
                isEngaged = true
                currentLookSeconds = 0
                metrics.lookCount += 1
            }
            currentLookSeconds += elapsed
            metrics.longestLookSeconds = max(metrics.longestLookSeconds, currentLookSeconds)
            commit(zone: zone, elapsed: elapsed, isSpeaking: isSpeaking, isOnScreen: true)
            return
        }

        if hasCommittedBreak {
            commit(zone: zone, elapsed: elapsed, isSpeaking: isSpeaking, isOnScreen: false)
            return
        }

        pending.append((zone, elapsed, isSpeaking))
        let awaySoFar = pending.reduce(0) { $0 + $1.elapsed }
        guard awaySoFar >= Self.graceWindow else { return }

        // Long enough to be a real break: close the look and bank the time.
        if isEngaged {
            isEngaged = false
            metrics.breakCount += 1
            currentLookSeconds = 0
        }
        for item in pending {
            commit(zone: item.zone, elapsed: item.elapsed, isSpeaking: item.isSpeaking, isOnScreen: false)
        }
        pending.removeAll()
        hasCommittedBreak = true
    }

    /// The face left the frame: end the current look without blaming the user.
    mutating func faceLost() {
        pending.removeAll()
        hasCommittedBreak = false
        isEngaged = false
        currentLookSeconds = 0
    }

    mutating func reset() {
        self = GazeMetricsAccumulator()
    }

    private mutating func commit(zone: GazeZone, elapsed: TimeInterval, isSpeaking: Bool, isOnScreen: Bool) {
        metrics.trackedSeconds += elapsed
        metrics.zoneSeconds[zone, default: 0] += elapsed
        if isOnScreen { metrics.onScreenSeconds += elapsed }
        if isSpeaking {
            metrics.speakingSeconds += elapsed
            if isOnScreen { metrics.speakingOnScreenSeconds += elapsed }
        }
    }
}
