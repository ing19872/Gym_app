import CoreGraphics
import CoreVideo
import Foundation
import TrainingCore
import VBTMath
import Vision

/// Tracks the athlete's wrist joint via `VNDetectHumanBodyPoseRequest` (used for dumbbell movements
/// and bodyweight jumps when a CoreML equipment model is unnecessary or unavailable).
public final class VisionPoseWristTracker: TargetTracker, @unchecked Sendable {
    public let limbSide: LimbSide
    public let minConfidence: Float

    public init(limbSide: LimbSide = .bilateral, minConfidence: Float = 0.4) {
        self.limbSide = limbSide
        self.minConfidence = minConfidence
    }

    public func process(pixelBuffer: CVPixelBuffer, timestampSec: Double) -> RawTrackSample? {
        let width = Double(CVPixelBufferGetWidth(pixelBuffer))
        let height = Double(CVPixelBufferGetHeight(pixelBuffer))
        guard width > 0, height > 0 else { return nil }

        let request = VNDetectHumanBodyPoseRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        do {
            try handler.perform([request])
        } catch {
            return nil
        }

        guard let observation = request.results?.first else { return nil }

        let candidateJoints: [VNHumanBodyPoseObservation.JointName]
        switch limbSide {
        case .left:
            candidateJoints = [.leftWrist]
        case .right:
            candidateJoints = [.rightWrist]
        case .bilateral:
            candidateJoints = [.rightWrist, .leftWrist]
        }

        let bestPoint = candidateJoints.compactMap { joint -> VNRecognizedPoint? in
            guard let pt = try? observation.recognizedPoint(joint),
                  pt.confidence >= minConfidence else {
                return nil
            }
            return pt
        }.max(by: { $0.confidence < $1.confidence })

        guard let wrist = bestPoint else { return nil }

        // Vision pose coordinates use bottom-left normalised origin; convert to top-left pixel space.
        let xPx = Double(wrist.location.x) * width
        let yPx = (1.0 - Double(wrist.location.y)) * height
        return RawTrackSample(
            timestampSec: timestampSec,
            xPx: xPx,
            yPx: yPx,
            confidence: Double(wrist.confidence)
        )
    }

    public func reset() {
        // Stateless per-frame pose estimation; nothing to clear.
    }
}
