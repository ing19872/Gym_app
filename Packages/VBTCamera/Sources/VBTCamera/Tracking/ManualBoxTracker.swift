import CoreGraphics
import CoreVideo
import Foundation
import VBTMath
import Vision

/// Tracks an arbitrary user-tapped bounding box (e.g. a kettlebell, medicine ball, or sled)
/// frame-to-frame using `VNTrackObjectRequest`.
public final class ManualBoxTracker: TargetTracker, @unchecked Sendable {
    private let initialNormalizedBox: CGRect
    private let lock = NSLock()
    private var generation: UInt64 = 0
    private var sequenceHandler = VNSequenceRequestHandler()
    private var currentObservation: VNDetectedObjectObservation

    /// - Parameter initialNormalizedBox: Normalised bounding box in Vision coordinates (bottom-left origin).
    public init(initialNormalizedBox: CGRect) {
        self.initialNormalizedBox = initialNormalizedBox
        self.currentObservation = VNDetectedObjectObservation(boundingBox: initialNormalizedBox)
    }

    public func process(pixelBuffer: CVPixelBuffer, timestampSec: Double) -> RawTrackSample? {
        let width = Double(CVPixelBufferGetWidth(pixelBuffer))
        let height = Double(CVPixelBufferGetHeight(pixelBuffer))
        guard width > 0, height > 0 else { return nil }

        lock.lock()
        let activeGeneration = generation
        let observation = currentObservation
        let handler = sequenceHandler
        lock.unlock()

        let request = VNTrackObjectRequest(detectedObjectObservation: observation)
        request.trackingLevel = .accurate

        do {
            try handler.perform([request], on: pixelBuffer, orientation: .up)
        } catch {
            return nil
        }

        guard let updated = request.results?.first as? VNDetectedObjectObservation,
              updated.confidence >= 0.25 else {
            return nil
        }

        lock.lock()
        if generation == activeGeneration {
            currentObservation = updated
        }
        lock.unlock()

        let box = updated.boundingBox
        let xPx = Double(box.midX) * width
        let yPx = (1.0 - Double(box.midY)) * height
        return RawTrackSample(
            timestampSec: timestampSec,
            xPx: xPx,
            yPx: yPx,
            confidence: Double(updated.confidence)
        )
    }

    public func reset() {
        lock.lock()
        generation &+= 1
        sequenceHandler = VNSequenceRequestHandler()
        currentObservation = VNDetectedObjectObservation(boundingBox: initialNormalizedBox)
        lock.unlock()
    }
}
