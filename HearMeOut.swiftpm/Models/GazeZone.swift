//  Created by Sam on 29/08/2026.
//

import Foundation

/// Where the user is looking, relative to the device. The raw values are the
/// class labels the Core ML gaze classifiers are trained with, so they must
/// stay in sync with `MLTraining/` and with the personalization flow.
enum GazeZone: String, CaseIterable, Sendable, Hashable {
    /// Looking at the screen (or the camera just above it).
    case center
    case left
    case right
    case up
    case down

    var isOnScreen: Bool {
        self == .center
    }

    /// The label this zone becomes when its eye crop is flipped horizontally.
    /// Both classifiers see every eye in one canonical orientation, so the
    /// flipped eye's left/right answer has to be swapped back.
    var mirrored: GazeZone {
        switch self {
        case .left: .right
        case .right: .left
        case .center, .up, .down: self
        }
    }
}

/// A probability per zone. Missing zones count as 0.
typealias GazeDistribution = [GazeZone: Double]

extension Dictionary where Key == GazeZone, Value == Double {
    var mostLikely: (zone: GazeZone, probability: Double)? {
        self.max { $0.value < $1.value }.map { ($0.key, $0.value) }
    }

    /// Swaps left/right — see `GazeZone.mirrored`.
    var mirrored: GazeDistribution {
        Dictionary(uniqueKeysWithValues: map { ($0.key.mirrored, $0.value) })
    }

    /// Scales the values so they sum to 1 (no-op for an all-zero input).
    var normalized: GazeDistribution {
        let total = values.reduce(0, +)
        guard total > 0 else { return self }
        return mapValues { $0 / total }
    }
}
