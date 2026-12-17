import Foundation
import TrainingCore

/// Metric scale calibration output ready for `VBTMath.ScaleCalibrator` and persistence.
public struct CalibrationResult: Codable, Equatable, Hashable, Sendable {
    public let metersPerPixel: Double
    public let method: CalibrationMethod
    public let calibrationValueMm: Double?

    public init(
        metersPerPixel: Double,
        method: CalibrationMethod,
        calibrationValueMm: Double?
    ) {
        self.metersPerPixel = metersPerPixel
        self.method = method
        self.calibrationValueMm = calibrationValueMm
    }
}

/// Selects the optimal calibration strategy for the active device capabilities and exercise tracking mode.
public enum CalibrationStrategyResolver: Sendable {
    /// Recommends the calibration method to use prior to recording.
    /// - Parameters:
    ///   - trackingMode: Selected movement tracking mode (`barbellPlate`, `dumbbellPose`, etc.).
    ///   - supportsLiDAR: Whether the device supports `ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)`.
    ///   - userHeightCm: Optional athlete height from Settings (used as a zero-tap fallback on non-LiDAR iPhones).
    public static func recommendedMethod(
        trackingMode: TrackingMode,
        supportsLiDAR: Bool,
        userHeightCm: Double?
    ) -> CalibrationMethod {
        if trackingMode == .barbellPlate {
            return .plateDiameter
        }
        if supportsLiDAR {
            return .lidarOneshot
        }
        if let height = userHeightCm, height.isFinite, height > 0 {
            return .heightSkeleton
        }
        return .referenceLength
    }
}
