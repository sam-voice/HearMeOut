//  HearMeOut — Reading Mode
//

import Foundation

/// Follows a live transcript through a passage word by word.
///
/// Speech recognition revises its partial results as you talk, so each
/// update re-aligns the whole transcript from the start rather than
/// appending. Alignment is greedy: each spoken word may match one of the next
/// few passage words; passage words it jumps over count as skipped.
struct ReadingTracker: Equatable {
    enum WordState: Equatable {
        case upcoming
        case read
        case skipped
    }

    let words: [String]
    private(set) var states: [WordState]

    /// How far ahead a spoken word may match, so a skipped or misheard word
    /// doesn't stall tracking.
    private let lookahead = 4

    init(passage: ReadingPassage) {
        words = passage.text.split(separator: " ").map(String.init)
        states = Array(repeating: .upcoming, count: words.count)
    }

    /// Index of the next word to read, or nil when finished.
    var currentIndex: Int? {
        let lastTouched = states.lastIndex { $0 != .upcoming } ?? -1
        let next = lastTouched + 1
        return next < words.count ? next : nil
    }

    var readCount: Int {
        states.count { $0 == .read }
    }

    var accuracy: Double {
        let attempted = states.count { $0 != .upcoming }
        return attempted > 0 ? Double(readCount) / Double(attempted) : 0
    }

    var isFinished: Bool {
        currentIndex == nil
    }

    mutating func update(transcript: String) {
        let normalizedPassage = words.map(Self.normalize)
        var newStates = Array(repeating: WordState.upcoming, count: words.count)
        var cursor = 0

        for spoken in transcript.split(separator: " ").map({ Self.normalize(String($0)) }) where !spoken.isEmpty {
            guard cursor < words.count else { break }
            let window = cursor ..< min(cursor + lookahead, words.count)
            guard let match = window.first(where: { normalizedPassage[$0] == spoken }) else { continue }
            for skipped in cursor ..< match {
                newStates[skipped] = .skipped
            }
            newStates[match] = .read
            cursor = match + 1
        }
        states = newStates
    }

    mutating func reset() {
        states = Array(repeating: .upcoming, count: words.count)
    }

    private static func normalize(_ word: String) -> String {
        word.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
