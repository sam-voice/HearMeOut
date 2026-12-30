//  HearMeOut — Reading Mode
//

import Foundation

struct ReadingPassage: Identifiable, Hashable {
    let id: String
    let title: String
    let text: String

    static let all: [ReadingPassage] = [
        ReadingPassage(
            id: "morning",
            title: "A Quiet Morning",
            text: "The sun rose slowly over the quiet town. A baker opened her shop and the smell of warm bread drifted into the street. Children walked to school, talking and laughing, while an old man fed the birds in the park."
        ),
        ReadingPassage(
            id: "voice",
            title: "Finding Your Voice",
            text: "Speaking clearly is a skill anyone can learn. Take a slow breath before you begin. Look up from the page now and then, and let your words land. Every time you practice, your voice grows a little more confident."
        ),
        ReadingPassage(
            id: "ocean",
            title: "The Ocean",
            text: "The ocean covers most of our planet, yet much of it remains unexplored. Deep below the waves live creatures that glow in the dark, giant squid, and fish that have never seen sunlight."
        ),
    ]
}
