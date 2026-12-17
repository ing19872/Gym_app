import Foundation

public enum ScaleCalibrator: Sendable {
    public static func metersPerPixel(
        plateDiameterMeters: Double,
        detectedDiameterPx: Double
    ) throws -> Double {
        try ratio(numerator: plateDiameterMeters, denominator: detectedDiameterPx)
    }

    public static func metersPerPixel(
        depthMeters: Double,
        focalLengthPx: Double
    ) throws -> Double {
        try ratio(numerator: depthMeters, denominator: focalLengthPx)
    }

    public static func metersPerPixel(
        referenceMeters: Double,
        pixelDistance: Double
    ) throws -> Double {
        try ratio(numerator: referenceMeters, denominator: pixelDistance)
    }

    /// Converts pixel-space tracking samples into metric coordinates (`yMeters` increasing upwards).
    /// Non-finite samples are dropped so corrupted detections cannot propagate `NaN` downstream.
    public static func convertToMetric(
        samples: [RawTrackSample],
        metersPerPixel: Double,
        frameHeightPx: Double
    ) -> [MetricTrackSample] {
        guard metersPerPixel.isFinite, metersPerPixel > 0, frameHeightPx.isFinite, frameHeightPx > 0 else {
            return []
        }
        return samples.compactMap { sample in
            guard sample.timestampSec.isFinite, sample.xPx.isFinite, sample.yPx.isFinite else {
                return nil
            }
            let xMeters = sample.xPx * metersPerPixel
            let yMeters = (frameHeightPx - sample.yPx) * metersPerPixel
            guard xMeters.isFinite, yMeters.isFinite else {
                return nil
            }
            return MetricTrackSample(
                timestampSec: sample.timestampSec,
                xMeters: xMeters,
                yMeters: yMeters
            )
        }
    }

    private static func ratio(numerator: Double, denominator: Double) throws -> Double {
        guard numerator.isFinite, denominator.isFinite, numerator > 0, denominator > 0 else {
            throw CalibrationError.invalidScaleInput
        }
        let result = numerator / denominator
        guard result.isFinite, result > 0 else {
            throw CalibrationError.invalidScaleInput
        }
        return result
    }
}
