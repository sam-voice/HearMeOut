//  Created by Sukhrob on 13/09/26.
//

import AVFoundation
import Observation
import Speech

public actor SpeechRecognizer: Observable {
    public enum RecognizerError: Error {
        case nilRecognizer
        case notAuthorizedToRecognize
        case notPermittedToRecord
        case recognizerIsUnavailable

        public var message: String {
            switch self {
            case .nilRecognizer: return "Can't initialize speech recognizer"
            case .notAuthorizedToRecognize: return "Not authorized to recognize speech"
            case .notPermittedToRecord: return "Not permitted to record audio"
            case .recognizerIsUnavailable: return "Recognizer is unavailable"
            }
        }
    }

    @MainActor public var transcript: String = "" {
        didSet { onTranscriptChange?(transcript) }
    }

    /// Called on the main actor whenever `transcript` changes. This actor
    /// isn't `@Observable`, so views use this to follow the transcript live.
    @MainActor public var onTranscriptChange: ((String) -> Void)?

    /// Every recognized word with the time it was spoken. This is what makes
    /// pace, pauses and filler rate measurable.
    @MainActor var onSegmentsChange: (([SpeechSegment]) -> Void)?

    /// Called when the microphone starts or stops hearing the user talk.
    @MainActor var onVoiceActivityChange: ((Bool) -> Void)?

    private var audioEngine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let recognizer: SFSpeechRecognizer?
    private let voiceActivity = VoiceActivityDetector()

    /**
     Initializes a new speech recognizer. If this is the first time you've used the class, it
     requests access to the speech recognizer and the microphone.
     */
    public init() {
        recognizer = SFSpeechRecognizer()
        guard recognizer != nil else {
            transcribe(RecognizerError.nilRecognizer)
            return
        }

        Task {
            do {
                guard await SFSpeechRecognizer.hasAuthorizationToRecognize() else {
                    throw RecognizerError.notAuthorizedToRecognize
                }
                guard await AVAudioSession.sharedInstance().hasPermissionToRecord() else {
                    throw RecognizerError.notPermittedToRecord
                }
            } catch {
                transcribe(error)
            }
        }
    }

    @MainActor public func startTranscribing() {
        Task {
            await transcribe()
        }
    }

    @MainActor public func resetTranscript() {
        Task {
            await reset()
        }
    }

    @MainActor public func stopTranscribing() {
        Task {
            await reset()
        }
    }

    /**
     Begin transcribing audio.

     Creates a `SFSpeechRecognitionTask` that transcribes speech to text until you call `stopTranscribing()`.
     The resulting transcription is continuously written to the published `transcript` property.
     */
    private func transcribe() {
        guard let recognizer, recognizer.isAvailable else {
            transcribe(RecognizerError.recognizerIsUnavailable)
            return
        }

        voiceActivity.reset()
        do {
            let (audioEngine, request) = try Self.prepareEngine(
                onDevice: recognizer.supportsOnDeviceRecognition,
                voiceActivity: voiceActivity
            ) { [weak self] isSpeaking in
                self?.report(isSpeaking: isSpeaking)
            }
            self.audioEngine = audioEngine
            self.request = request
            task = recognizer.recognitionTask(with: request, resultHandler: { [weak self] result, error in
                self?.recognitionHandler(audioEngine: audioEngine, result: result, error: error)
            })
        } catch {
            reset()
            transcribe(error)
        }
    }

    /// Reset the speech recognizer.
    private func reset() {
        voiceActivity.reset()
        report(isSpeaking: false)
        task?.cancel()
        audioEngine?.stop()
        audioEngine = nil
        request = nil
        task = nil
    }

    private static func prepareEngine(
        onDevice: Bool,
        voiceActivity: VoiceActivityDetector,
        onVoiceActivityChange: @escaping @Sendable (Bool) -> Void
    ) throws -> (AVAudioEngine, SFSpeechAudioBufferRecognitionRequest) {
        let audioEngine = AVAudioEngine()

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        // Keep everything on the device where the locale's model allows it:
        // no network round trip, and the app works with no connection.
        request.requiresOnDeviceRecognition = onDevice
        request.addsPunctuation = true

        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .measurement, options: .duckOthers)
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        let inputNode = audioEngine.inputNode

        let recordingFormat = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { (buffer: AVAudioPCMBuffer, _: AVAudioTime) in
            request.append(buffer)
            if let isSpeaking = voiceActivity.update(with: buffer) {
                onVoiceActivityChange(isSpeaking)
            }
        }
        audioEngine.prepare()
        try audioEngine.start()

        return (audioEngine, request)
    }

    private nonisolated func recognitionHandler(audioEngine: AVAudioEngine, result: SFSpeechRecognitionResult?, error: Error?) {
        let receivedFinalResult = result?.isFinal ?? false
        let receivedError = error != nil

        if receivedFinalResult || receivedError {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }

        if let result {
            transcribe(result.bestTranscription.formattedString)
            let segments = result.bestTranscription.segments.map {
                SpeechSegment(text: $0.substring, start: $0.timestamp, duration: $0.duration)
            }
            Task { @MainActor [segments] in
                onSegmentsChange?(segments)
            }
        }
    }

    private nonisolated func report(isSpeaking: Bool) {
        Task { @MainActor in
            onVoiceActivityChange?(isSpeaking)
        }
    }

    private nonisolated func transcribe(_ message: String) {
        Task { @MainActor in
            transcript = message
        }
    }

    private nonisolated func transcribe(_ error: Error) {
        var errorMessage = ""
        if let error = error as? RecognizerError {
            errorMessage += error.message
        } else {
            errorMessage += error.localizedDescription
        }
        Task { @MainActor [errorMessage] in
            transcript = "<< \(errorMessage) >>"
        }
    }
}

extension SFSpeechRecognizer {
    static func hasAuthorizationToRecognize() async -> Bool {
        await withCheckedContinuation { continuation in
            requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }
}

extension AVAudioSession {
    func hasPermissionToRecord() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { authorized in
                continuation.resume(returning: authorized)
            }
        }
    }
}
