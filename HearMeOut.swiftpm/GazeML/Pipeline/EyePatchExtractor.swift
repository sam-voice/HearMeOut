//  HearMeOut — Core ML gaze pipeline
//

import CoreImage
import CoreImage.CIFilterBuiltins
import Vision

/// One eye, cropped and normalized the same way the training data was.
///
/// Both classifiers (the bundled MPIIGaze model and the personal model) are
/// trained on a single canonical eye orientation: the eye that appears on the
/// image's left. The other eye is flipped horizontally to match, so
/// `isFlipped` tells the caller to mirror that eye's left/right answer back.
struct EyePatch: Sendable {
    let image: CGImage
    let isFlipped: Bool
}

/// What Vision found on the face in one frame.
struct FaceMeasurement: Sendable {
    let eyes: [EyePatch]
    /// Head rotation in degrees, Vision's sign convention.
    let headYaw: Double
    let headPitch: Double
}

/// Finds the primary face with Vision and cuts out an upright eye patch for
/// each eye. This replaces the old hand-written pupil-offset geometry: we no
/// longer measure gaze ourselves, we only prepare the image a Core ML model
/// classifies.
struct EyePatchExtractor: Sendable {
    /// Matches MPIIGaze's normalized eye images (60×36), so the bundled model
    /// sees the same framing at runtime as during training.
    static let patchSize = CGSize(width: 60, height: 36)

    /// Patch width relative to the corner-to-corner eye width. MPIIGaze's
    /// normalized patches show some skin around the eye; ~1.8× matches that.
    private let widthPadding: CGFloat = 1.8

    private let context = CIContext(options: [.cacheIntermediates: false])

    /// `image` must already be upright (see `CameraFeed`).
    func measure(_ image: CIImage) async throws -> FaceMeasurement? {
        let request = DetectFaceLandmarksRequest()
        let faces = try await request.perform(on: image)

        guard
            let face = faces.max(by: { $0.boundingBox.area < $1.boundingBox.area }),
            let landmarks = face.landmarks
        else {
            return nil
        }

        let size = image.extent.size
        let leftContour = landmarks.leftEye.pointsInImageCoordinates(size, origin: .lowerLeft)
        let rightContour = landmarks.rightEye.pointsInImageCoordinates(size, origin: .lowerLeft)

        let eyes = [EyeOutline(contour: leftContour), EyeOutline(contour: rightContour)]
            .compactMap { $0 }
            .sorted { $0.center.x < $1.center.x }
        guard !eyes.isEmpty else { return nil }

        // The face's roll, measured from the line between both eye centers.
        // Rotating each patch by this keeps the eye level, like MPIIGaze's
        // normalization does.
        let roll: CGFloat
        if eyes.count == 2 {
            roll = atan2(eyes[1].center.y - eyes[0].center.y, eyes[1].center.x - eyes[0].center.x)
        } else {
            roll = eyes[0].angle
        }

        let patches = eyes.enumerated().compactMap { index, eye in
            // index 0 is the eye on the image's left: canonical orientation.
            patch(for: eye, in: image, roll: roll, flip: index == 1)
        }

        return FaceMeasurement(
            eyes: patches,
            headYaw: face.yaw.converted(to: .degrees).value,
            headPitch: face.pitch.converted(to: .degrees).value
        )
    }

    private func patch(for eye: EyeOutline, in image: CIImage, roll: CGFloat, flip: Bool) -> EyePatch? {
        // The patch height follows from the fixed 60×36 aspect ratio.
        let width = eye.width * widthPadding
        guard width > 4 else { return nil }

        let scale = Self.patchSize.width / width

        // Move the eye center to the origin, level it, scale it to the patch
        // size, then shift so the patch starts at (0, 0).
        var transform = CGAffineTransform(translationX: -eye.center.x, y: -eye.center.y)
            .concatenating(CGAffineTransform(rotationAngle: -roll))
            .concatenating(CGAffineTransform(scaleX: flip ? -scale : scale, y: scale))
        transform = transform.concatenating(
            CGAffineTransform(translationX: Self.patchSize.width / 2, y: Self.patchSize.height / 2)
        )

        let mono = CIFilter.colorControls()
        mono.inputImage = image.clampedToExtent().transformed(by: transform)
        mono.saturation = 0
        mono.contrast = 1.1

        guard
            let output = mono.outputImage,
            let cgImage = context.createCGImage(output, from: CGRect(origin: .zero, size: Self.patchSize))
        else {
            return nil
        }
        return EyePatch(image: cgImage, isFlipped: flip)
    }
}

/// Geometry of one eye contour in image coordinates.
private struct EyeOutline {
    let center: CGPoint
    let width: CGFloat
    /// Angle of the corner-to-corner line, used when only one eye is visible.
    let angle: CGFloat

    init?(contour: [CGPoint]) {
        guard contour.count >= 2 else { return nil }

        // The eye corners are the two contour points farthest apart.
        var best = (contour[0], contour[0], CGFloat(0))
        for i in contour.indices {
            for j in contour.indices where j > i {
                let distance = hypot(contour[i].x - contour[j].x, contour[i].y - contour[j].y)
                if distance > best.2 { best = (contour[i], contour[j], distance) }
            }
        }
        guard best.2 > 0 else { return nil }

        let (a, b) = best.0.x <= best.1.x ? (best.0, best.1) : (best.1, best.0)
        center = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        width = best.2
        angle = atan2(b.y - a.y, b.x - a.x)
    }
}

private extension NormalizedRect {
    var area: CGFloat {
        width * height
    }
}
