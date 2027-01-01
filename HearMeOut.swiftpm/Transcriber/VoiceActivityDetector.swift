//  HearMeOut — is the user talking right now?
//

import AVFoundation
import Foundation
import Synchronization

/// Decides, from the loudness of each audio buffer, whether the microphone is
/// hearing the user speak.
///
/// This exists because gaze means different things while talking and while
/// listening: speakers hold the listener's eyes roughly 40% of the time while
/// they talk and 60-75% while they listen, so scoring both against one target
/// would mark normal behaviour wrong half the time.
///
/// Called from the audio tap, off the main actor, so the state is behind a
/// mutex.
final class VoiceActivityDetector: Sendable {
    /// Below this the signal is silence no matter what the room sounds like.
    private static let absoluteFloor: Float = 0.004
    /// How much louder than the room it has to be to count as speech.
    private static let speechMultiplier: Float = 3.5
    /// Keep reporting speech this long after the sound drops, so ordinary
    /// gaps between words don't register as going quiet.
    private static let hangover: TimeInterval = 0.45

    private struct State {
        var isSpeaking = false
        var noiseFloor: Float = Self.initialNoiseFloor
        var quietSeconds: TimeInterval = 0

        static let initialNoiseFloor: Float = 0.001
    }

    private let state = Mutex(State())

    /// Feeds one buffer in. Returns the new value only when it changed, so
    /// callers can publish without thrashing.
    func update(with buffer: AVAudioPCMBuffer) -> Bool? {
        guard let level = Self.rms(of: buffer), buffer.format.sampleRate > 0 else { return nil }
        let duration = Double(buffer.frameLength) / buffer.format.sampleRate

        return state.withLock { state -> Bool? in
            let threshold = max(state.noiseFloor * Self.speechMultiplier, Self.absoluteFloor)

            if level > threshold {
                state.quietSeconds = 0
                guard !state.isSpeaking else { return nil }
                state.isSpeaking = true
                return true
            }

            // Learn the room, but only while it's quiet — otherwise the
            // user's own voice would raise the bar until they go unheard.
            state.noiseFloor = state.noiseFloor * 0.95 + level * 0.05
            state.quietSeconds += duration
            guard state.isSpeaking, state.quietSeconds >= Self.hangover else { return nil }
            state.isSpeaking = false
            return false
        }
    }

    func reset() {
        state.withLock { $0 = State() }
    }

    private static func rms(of buffer: AVAudioPCMBuffer) -> Float? {
        guard let channel = buffer.floatChannelData?[0] else { return nil }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return nil }
        var sum: Float = 0
        for index in 0 ..< count {
            let sample = channel[index]
            sum += sample * sample
        }
        return (sum / Float(count)).squareRoot()
    }
}
