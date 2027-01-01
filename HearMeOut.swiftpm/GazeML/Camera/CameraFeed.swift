//  HearMeOut — Core ML gaze pipeline
//

import AVFoundation
import CoreImage

/// Front-camera capture. Delivers upright, mirrored (selfie) frames so the
/// rest of the pipeline never has to think about sensor orientation. The
/// frames are never displayed — they only feed the gaze classifier.
///
/// `@unchecked Sendable`: `session` is only configured on `sessionQueue`, and
/// frames arrive on `frameQueue`; AVFoundation itself is thread-safe for the
/// start/stop calls made here.
final class CameraFeed: NSObject, @unchecked Sendable {
    enum CameraError: Error {
        case notAuthorized
        case unavailable
    }

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "HearMeOut.camera.session")
    private let frameQueue = DispatchQueue(label: "HearMeOut.camera.frames")
    private let output = AVCaptureVideoDataOutput()
    private var isConfigured = false

    /// Called on a background queue for every frame.
    var onFrame: (@Sendable (CIImage, TimeInterval) -> Void)?

    func start() async throws {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            throw CameraError.notAuthorized
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async { [self] in
                do {
                    try configureIfNeeded()
                    if !session.isRunning { session.startRunning() }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func stop() {
        sessionQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configureIfNeeded() throws {
        guard !isConfigured else { return }

        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
            let input = try? AVCaptureDeviceInput(device: device)
        else {
            throw CameraError.unavailable
        }

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        // Reading Mode records audio with its own AVAudioSession setup; don't
        // let the capture session reconfigure it behind the recognizer's back.
        session.automaticallyConfiguresApplicationAudioSession = false
        session.sessionPreset = .high

        guard session.canAddInput(input), session.canAddOutput(output) else {
            throw CameraError.unavailable
        }
        session.addInput(input)

        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: frameQueue)
        session.addOutput(output)

        if let connection = output.connection(with: .video) {
            // Portrait + mirrored: the frame looks exactly like the preview.
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
        }
        isConfigured = true
    }
}

extension CameraFeed: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from _: AVCaptureConnection) {
        guard let pixelBuffer = sampleBuffer.imageBuffer else { return }
        let timestamp = sampleBuffer.presentationTimeStamp.seconds
        onFrame?(CIImage(cvPixelBuffer: pixelBuffer), timestamp)
    }
}
