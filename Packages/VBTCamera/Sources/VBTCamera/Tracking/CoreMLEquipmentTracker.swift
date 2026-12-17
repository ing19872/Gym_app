import CoreGraphics
import CoreML
import CoreVideo
import Foundation
import VBTMath
import Vision

/// Normalised object detection converted into pixel space for centroid track-lock evaluation.
public struct EquipmentDetection: Equatable, Hashable, Sendable {
    public let label: String
    public let centerPx: CGPoint
    public let confidence: Double
    public let boundingBoxPx: CGRect

    public init(
        label: String,
        centerPx: CGPoint,
        confidence: Double,
        boundingBoxPx: CGRect
    ) {
        self.label = label
        self.centerPx = centerPx
        self.confidence = confidence
        self.boundingBoxPx = boundingBoxPx
    }
}

/// CoreML-backed equipment tracker (`barbell_plate`, `dumbbell`, `loose_plate`).
///
/// Loads `EquipmentDetector` from `bundle` when present. If the `.mlmodelc` / `.mlpackage` has not
/// yet been trained and bundled, `isModelAvailable` is `false` and `process(...)` cleanly returns
/// `nil` so Vision pose or manual tracking fallback takes over seamlessly.
public final class CoreMLEquipmentTracker: TargetTracker, @unchecked Sendable {
    public let allowedLabels: Set<String>
    public let minConfidence: Double
    public let maxJumpPx: Double
    public let isModelAvailable: Bool

    private let visionModel: VNCoreMLModel?
    private let lock = NSLock()
    private var lastCentroidPx: CGPoint?

    public init(
        allowedLabels: Set<String> = ["barbell_plate", "dumbbell", "loose_plate"],
        minConfidence: Double = 0.35,
        maxJumpPx: Double = 160.0,
        bundle: Bundle = .main
    ) {
        self.allowedLabels = allowedLabels
        self.minConfidence = minConfidence
        self.maxJumpPx = maxJumpPx

        if let compiledURL = bundle.url(forResource: "EquipmentDetector", withExtension: "mlmodelc"),
           let mlModel = try? MLModel(contentsOf: compiledURL),
           let vnModel = try? VNCoreMLModel(for: mlModel) {
            self.visionModel = vnModel
            self.isModelAvailable = true
        } else if let packageURL = bundle.url(forResource: "EquipmentDetector", withExtension: "mlpackage"),
                  let compiledURL = try? MLModel.compileModel(at: packageURL),
                  let mlModel = try? MLModel(contentsOf: compiledURL),
                  let vnModel = try? VNCoreMLModel(for: mlModel) {
            self.visionModel = vnModel
            self.isModelAvailable = true
        } else {
            self.visionModel = nil
            self.isModelAvailable = false
        }
    }

    public func process(pixelBuffer: CVPixelBuffer, timestampSec: Double) -> RawTrackSample? {
        guard let visionModel else { return nil }

        let width = Double(CVPixelBufferGetWidth(pixelBuffer))
        let height = Double(CVPixelBufferGetHeight(pixelBuffer))
        guard width > 0, height > 0 else { return nil }

        let request = VNCoreMLRequest(model: visionModel)
        request.imageCropAndScaleOption = .scaleFill

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        do {
            try handler.perform([request])
        } catch {
            return nil
        }

        guard let observations = request.results as? [VNRecognizedObjectObservation] else {
            return nil
        }

        let detections: [EquipmentDetection] = observations.compactMap { obs in
            guard let topLabel = obs.labels.first else { return nil }
            let box = obs.boundingBox
            // Vision boundingBox uses bottom-left normalised origin; convert to top-left pixel coordinates.
            let centerX = (box.midX) * width
            let centerY = (1.0 - box.midY) * height
            let rectPx = CGRect(
                x: box.minX * width,
                y: (1.0 - box.maxY) * height,
                width: box.width * width,
                height: box.height * height
            )
            return EquipmentDetection(
                label: topLabel.identifier,
                centerPx: CGPoint(x: centerX, y: centerY),
                confidence: Double(topLabel.confidence),
                boundingBoxPx: rectPx
            )
        }

        lock.lock()
        let previous = lastCentroidPx
        lock.unlock()

        guard let selected = Self.selectBestDetection(
            from: detections,
            allowedLabels: allowedLabels,
            lastCentroidPx: previous,
            minConfidence: minConfidence,
            maxJumpPx: maxJumpPx
        ) else {
            return nil
        }

        lock.lock()
        lastCentroidPx = selected.centerPx
        lock.unlock()

        return RawTrackSample(
            timestampSec: timestampSec,
            xPx: Double(selected.centerPx.x),
            yPx: Double(selected.centerPx.y),
            confidence: selected.confidence
        )
    }

    public func reset() {
        lock.lock()
        lastCentroidPx = nil
        lock.unlock()
    }

    /// Selects the active equipment detection while maintaining nearest-centroid track lock so a
    /// static high-confidence plate on a background weight horn never steals focus from the moving bar.
    public static func selectBestDetection(
        from detections: [EquipmentDetection],
        allowedLabels: Set<String>,
        lastCentroidPx: CGPoint?,
        minConfidence: Double = 0.35,
        maxJumpPx: Double = 160.0
    ) -> EquipmentDetection? {
        let candidates = detections.filter {
            allowedLabels.contains($0.label) && $0.confidence >= minConfidence
        }
        guard !candidates.isEmpty else { return nil }

        guard let last = lastCentroidPx else {
            return candidates.max(by: { $0.confidence < $1.confidence })
        }

        let nearby = candidates.compactMap { det -> (detection: EquipmentDetection, distance: Double)? in
            let dist = hypot(Double(det.centerPx.x - last.x), Double(det.centerPx.y - last.y))
            return dist <= maxJumpPx ? (det, dist) : nil
        }
        return nearby.min(by: { $0.distance < $1.distance })?.detection
    }
}
