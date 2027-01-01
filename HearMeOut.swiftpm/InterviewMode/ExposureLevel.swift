//  HearMeOut — the exposure ladder
//

import Foundation

/// How demanding the practice audience is.
///
/// The best-evidenced treatment for public-speaking anxiety is graded
/// exposure — virtual-reality exposure therapy works, and self-guided
/// versions work too. The mechanism isn't the headset, it's facing a
/// slightly harder audience than last time and discovering it was survivable.
/// This ladder reproduces that on a phone.
enum ExposureLevel: Int, CaseIterable, Identifiable, Codable, Sendable {
    case emptyRoom = 0
    case oneListener = 1
    case smallPanel = 2
    case liveAudience = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .emptyRoom: "Empty room"
        case .oneListener: "One listener"
        case .smallPanel: "Small panel"
        case .liveAudience: "Live audience"
        }
    }

    var subtitle: String {
        switch self {
        case .emptyRoom: "Nobody's watching. Just get the words out."
        case .oneListener: "One person, listening kindly."
        case .smallPanel: "Three people. Share your attention."
        case .liveAudience: "Five people, and they won't all look back."
        }
    }

    /// How many faces to draw.
    var faceCount: Int {
        switch self {
        case .emptyRoom: 1
        case .oneListener: 1
        case .smallPanel: 3
        case .liveAudience: 5
        }
    }

    /// Whether the faces have their eyes open and are looking back.
    var isAttentive: Bool { self != .emptyRoom }

    /// Whether faces drift — glancing away, losing the smile — the way a
    /// real audience does. This is the part that has to be earned.
    var reacts: Bool { self == .liveAudience }

    var next: ExposureLevel? {
        ExposureLevel(rawValue: rawValue + 1)
    }

    /// Eye contact isn't scored in an empty room: there's nobody to hold.
    var scoresEyeContact: Bool { isAttentive }
}
