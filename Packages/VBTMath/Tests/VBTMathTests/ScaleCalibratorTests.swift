import Testing
@testable import VBTMath

@Test func computesScaleFromStandard450mmPlate() throws {
    let mpp = try ScaleCalibrator.metersPerPixel(plateDiameterMeters: 0.450, detectedDiameterPx: 180.0)
    #expect(abs(mpp - 0.0025) < 1e-6)
}

@Test func computesScaleFromLiDARDepthAndFocalLength() throws {
    let mpp = try ScaleCalibrator.metersPerPixel(depthMeters: 2.5, focalLengthPx: 1400.0)
    #expect(abs(mpp - (2.5 / 1400.0)) < 1e-6)
}

@Test func computesScaleFromReferenceLength() throws {
    let mpp = try ScaleCalibrator.metersPerPixel(referenceMeters: 1.75, pixelDistance: 1400.0)
    #expect(abs(mpp - 0.00125) < 1e-6)
}

@Test func flipsImageYSoUpwardMovementIsPositiveMeters() {
    let samples = [
        RawTrackSample(timestampSec: 0.0, xPx: 500, yPx: 1200, confidence: 1.0),
        RawTrackSample(timestampSec: 0.5, xPx: 500, yPx: 800, confidence: 1.0)
    ]
    let metric = ScaleCalibrator.convertToMetric(
        samples: samples,
        metersPerPixel: 0.002,
        frameHeightPx: 1920
    )
    #expect(metric.count == 2)
    #expect(abs(metric[0].xMeters - 1.0) < 1e-6)
    #expect(abs((metric[1].yMeters - metric[0].yMeters) - 0.80) < 1e-6)
}

@Test func rejectsZeroNegativeOrNonFiniteCalibrationInputs() {
    #expect(throws: CalibrationError.invalidScaleInput) {
        _ = try ScaleCalibrator.metersPerPixel(plateDiameterMeters: 0.45, detectedDiameterPx: 0)
    }
    #expect(throws: CalibrationError.invalidScaleInput) {
        _ = try ScaleCalibrator.metersPerPixel(plateDiameterMeters: -0.45, detectedDiameterPx: 180)
    }
    #expect(throws: CalibrationError.invalidScaleInput) {
        _ = try ScaleCalibrator.metersPerPixel(depthMeters: .nan, focalLengthPx: 1400)
    }
    #expect(throws: CalibrationError.invalidScaleInput) {
        _ = try ScaleCalibrator.metersPerPixel(depthMeters: 2.5, focalLengthPx: .infinity)
    }
    #expect(throws: CalibrationError.invalidScaleInput) {
        _ = try ScaleCalibrator.metersPerPixel(referenceMeters: 1.75, pixelDistance: -100)
    }
}
