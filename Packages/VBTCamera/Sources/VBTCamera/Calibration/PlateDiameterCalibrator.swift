import Foundation
import TrainingCore
import VBTMath

/// Standard weight-plate outer diameters used for single-frame pixel-to-metre calibration.
public enum PlateDiameterPreset: Equatable, Hashable, Sendable {
    case olympic450mm
    case bumper350mm
    case small250mm
    case custom(mm: Double)

    public var diameterMm: Double {
        switch self {
        case .olympic450mm: 450.0
        case .bumper350mm: 350.0
        case .small250mm: 250.0
        case let .custom(mm): mm
        }
    }

    public var diameterMeters: Double {
        diameterMm / 1000.0
    }
}

/// Calibrates metric scale from the detected pixel diameter of a known weight plate.
public enum PlateDiameterCalibrator: Sendable {
    public static func calibrate(
        preset: PlateDiameterPreset,
        detectedDiameterPx: Double
    ) throws -> CalibrationResult {
        let mpp = try ScaleCalibrator.metersPerPixel(
            plateDiameterMeters: preset.diameterMeters,
            detectedDiameterPx: detectedDiameterPx
        )
        return CalibrationResult(
            metersPerPixel: mpp,
            method: .plateDiameter,
            calibrationValueMm: preset.diameterMm
        )
    }
}
