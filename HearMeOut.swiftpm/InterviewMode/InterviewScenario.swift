//  HearMeOut — what to talk about
//

import Foundation

/// A short prompt to answer out loud.
///
/// Short beats long for practice that actually gets repeated, so every
/// scenario is one question with a one-minute answer rather than an
/// open-ended session.
struct InterviewScenario: Identifiable, Hashable, Sendable {
    let id: String
    let prompt: String
    /// A concrete way into the answer, for when the mind goes blank.
    let hint: String

    /// How long one answer runs.
    static let answerSeconds: TimeInterval = 60

    static let all: [InterviewScenario] = [
        InterviewScenario(
            id: "about-you",
            prompt: "Tell me about yourself.",
            hint: "Where you are now, how you got here, where you're going next."
        ),
        InterviewScenario(
            id: "proud",
            prompt: "What's a project you're proud of?",
            hint: "What it was, what you did, what changed because of it."
        ),
        InterviewScenario(
            id: "conflict",
            prompt: "Describe a disagreement you handled well.",
            hint: "The situation, what you tried, how it ended."
        ),
        InterviewScenario(
            id: "failure",
            prompt: "Tell me about something that went wrong.",
            hint: "Say what happened plainly, then what you do differently now."
        ),
        InterviewScenario(
            id: "why-you",
            prompt: "Why should we pick you?",
            hint: "Two strengths, each with an example."
        ),
        InterviewScenario(
            id: "questions",
            prompt: "What questions do you have for us?",
            hint: "Ask about the team, the work, or what success looks like."
        ),
    ]
}
