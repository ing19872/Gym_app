import CoreGraphics
import Foundation
import TrainingCore
import VBTMath

/// Non-LiDAR fallback calibrator using the athlete's configured standing height and full-body
/// skeleton pixel span (head-to-ankle / heel span).
public enum AthleteHeightCalibrator: Sendable {
    public static func calibrate(
        userHeightCm: Double,
        skeletonPixelHeight: Double
    ) throws -> CalibrationResult {
        guard userHeightCm.isFinite, userHeightCm > 0 else {
            throw CalibrationError.invalidScaleInput
        }
        let referenceMeters = userHeightCm / 100.0
        let mpp = try ScaleCalibrator.metersPerPixel(
            referenceMeters: referenceMeters,
            pixelDistance: skeletonPixelHeight
        )
        return CalibrationResult(
            metersPerPixel: mpp,
            method: .heightSkeleton,
            calibrationValueMm: userHeightCm * 10.0
        )
    }
}

/// Manual two-point reference-line calibrator (e.g. athlete taps two ends of a known 1.0 m rack
/// upright or box height on the preview frame).
public enum ReferenceLineCalibrator: Sendable {
    public static func calibrate(
        referenceMeters: Double,
        pointA: CGPoint,
        pointB: CGPoint
    ) throws -> CalibrationResult {
        let dx = Double(pointB.x - pointA.x)
        let dy = Double(pointB.y - pointA.y)
        let pixelDistance = hypot(dx, dy)
        let mpp = try ScaleCalibrator.metersPerPixel(
            referenceMeters: referenceMeters,
            pixelDistance: pixelDistance
        )
        return CalibrationResult(
            metersPerPixel: mpp,
            method: .referenceLength,
            calibrationValueMm: referenceMeters * 1000.0
        )
    }
}
