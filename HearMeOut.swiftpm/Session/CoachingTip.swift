//  HearMeOut — the one thing to change next time
//

import Foundation

/// A single, concrete change to try in the next session.
///
/// Deliberately one. Live feedback during a session competes with the task
/// itself, and a post-session dashboard of eight numbers tells the user
/// nothing about what to *do*. The app shows one prioritised tip, phrased as
/// an action.
struct CoachingTip: Equatable, Sendable {
    let headline: String
    let detail: String
    let systemImage: String
    var isPositive = false
}

extension CoachingTip {
    /// Picks the single highest-priority thing worth saying. Order matters:
    /// earlier cases are the ones that most change how the user comes across.
    static func make(for summary: SessionSummary) -> CoachingTip {
        let gaze = summary.scoresEyeContact ? summary.gaze : nil
        let speech = (summary.speech?.hasEnoughData ?? false) ? summary.speech : nil

        if gaze == nil, speech == nil {
            return CoachingTip(
                headline: "Give it a little longer",
                detail: "There wasn't enough in this session to read. Try a full minute of talking and we'll have something useful to tell you.",
                systemImage: "hourglass"
            )
        }

        if let gaze {
            let band = gaze.band
            let ratio = gaze.primaryRatio

            // Barely looking up at all: the thing that costs the most.
            if ratio < band.lower * 0.6 {
                return CoachingTip(
                    headline: "Look up more often",
                    detail: "You held eye contact \(percent(ratio)) of the time. Aim for about \(percent(band.midpoint)) — try finishing each sentence with your eyes up.",
                    systemImage: "eye"
                )
            }

            // Eyes on the floor is the classic nerves tell, and it reads very
            // differently from glancing sideways to think.
            if gaze.downRatio > 0.25 {
                return CoachingTip(
                    headline: "Watch the downward glances",
                    detail: "You spent \(percent(gaze.downRatio)) of the session looking down. Looking away to think is fine — but sideways reads as thinking, and down reads as retreating.",
                    systemImage: "arrow.down.circle"
                )
            }

            if gaze.verdict == .tooIntense {
                return CoachingTip(
                    headline: "You're allowed to look away",
                    detail: "You held eye contact \(percent(ratio)) of the time. Natural is closer to \(percent(band.midpoint)) — unbroken eye contact reads as intense, and glancing away while you think actually helps you find the words.",
                    systemImage: "eye.slash"
                )
            }

            // Shape of the looks, not just the total.
            if gaze.lookCount >= 4, gaze.meanLookSeconds < 1.5 {
                return CoachingTip(
                    headline: "Hold each look a little longer",
                    detail: "Your looks averaged \(seconds(gaze.meanLookSeconds)). A comfortable one lasts about three seconds — try holding until you finish the thought instead of the word.",
                    systemImage: "timer"
                )
            }

            if gaze.meanLookSeconds > 8, gaze.trackedSeconds > 20 {
                return CoachingTip(
                    headline: "Break your gaze between thoughts",
                    detail: "Your looks averaged \(seconds(gaze.meanLookSeconds)) without a break. Let your eyes move at each new point — it looks like thinking, not like losing your nerve.",
                    systemImage: "arrow.triangle.branch"
                )
            }

            if gaze.verdict == .tooLittle {
                return CoachingTip(
                    headline: "A bit more eye contact",
                    detail: "You were at \(percent(ratio)); \(percent(band.lower))-\(percent(band.upper)) is the natural range. One more look per point is all it takes.",
                    systemImage: "eye"
                )
            }
        }

        if let speech {
            switch speech.paceVerdict {
            case .tooFast:
                return CoachingTip(
                    headline: "Slow down a little",
                    detail: "You spoke at \(rate(speech.wordsPerMinute)). Audiences follow 120-150 best. The fix is usually less to say, not more willpower — cut a point and pause after each one.",
                    systemImage: "tortoise"
                )
            case .tooSlow:
                return CoachingTip(
                    headline: "Pick up the pace",
                    detail: "You spoke at \(rate(speech.wordsPerMinute)). Below about 100 the listener drifts — try moving faster through the setup and saving the slow delivery for your key line.",
                    systemImage: "hare"
                )
            case .good:
                break
            }

            if speech.fillersPerMinute > 6 {
                let filler = speech.mostUsedFiller.map { "\u{201C}\($0)\u{201D}" } ?? "filler words"
                return CoachingTip(
                    headline: "Trade fillers for silence",
                    detail: "\(filler) came up \(rate(speech.fillersPerMinute, unit: "times a minute")). Next time, when you feel one coming, just close your mouth — a pause sounds far more composed than \(filler).",
                    systemImage: "waveform"
                )
            }

            if speech.secondsBetweenPauses > 12, speech.elapsedSeconds > 25 {
                return CoachingTip(
                    headline: "Put in more pauses",
                    detail: "You went \(seconds(speech.secondsBetweenPauses)) at a stretch without a break. Strong speakers pause every few seconds — and right before the line they most want remembered.",
                    systemImage: "pause.circle"
                )
            }

            if speech.paceSwing < 15, speech.pace.count >= 4 {
                return CoachingTip(
                    headline: "Vary your pace",
                    detail: "Your speed barely moved all session, which is what makes a talk sound read aloud. Slow to around 110 for your key point, then move faster through the link to the next one.",
                    systemImage: "waveform.path.ecg"
                )
            }
        }

        if let accuracy = summary.readingAccuracy, accuracy < 0.85 {
            return CoachingTip(
                headline: "Read it a touch slower",
                detail: "You matched \(percent(accuracy)) of the passage. Skipped words usually mean the eyes are ahead of the voice — let the sentence finish before you move on.",
                systemImage: "text.book.closed"
            )
        }

        return CoachingTip(
            headline: "That was a good one",
            detail: "Nothing stood out to fix. Try the same again at the next level up, or with a prompt you haven't answered yet.",
            systemImage: "checkmark.seal",
            isPositive: true
        )
    }

    /// One thing that went well, shown alongside the tip so the session
    /// doesn't read as purely corrective.
    static func highlight(for summary: SessionSummary) -> String? {
        if let gaze = summary.scoresEyeContact ? summary.gaze : nil {
            if gaze.verdict == .natural {
                return "Your eye contact sat right in the natural range at \(percent(gaze.primaryRatio))."
            }
            if (GazeLookDuration.lower ... GazeLookDuration.upper).contains(gaze.meanLookSeconds) {
                return "Your looks averaged \(seconds(gaze.meanLookSeconds)) — a comfortable, natural length."
            }
        }
        if let speech = summary.speech, speech.hasEnoughData {
            if speech.paceVerdict == .good {
                return "You held a steady \(rate(speech.wordsPerMinute)), right where audiences follow best."
            }
            if speech.fillersPerMinute < 2 {
                return "Barely a filler word all session."
            }
        }
        if let accuracy = summary.readingAccuracy, accuracy >= 0.95 {
            return "You read \(percent(accuracy)) of the passage cleanly."
        }
        return nil
    }

    // MARK: - Formatting

    private static func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }

    private static func seconds(_ value: TimeInterval) -> String {
        "\(value.formatted(.number.precision(.fractionLength(1)))) s"
    }

    private static func rate(_ value: Double, unit: String = "words a minute") -> String {
        "\(value.rounded().formatted(.number.precision(.fractionLength(0)))) \(unit)"
    }
}
