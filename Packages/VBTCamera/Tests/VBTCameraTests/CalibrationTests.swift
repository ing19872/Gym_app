import CoreGraphics
import Testing
import TrainingCore
import VBTMath
@testable import VBTCamera

@Test func strategyResolverSelectsPlateDiameterForBarbellOnAllDevices() {
    #expect(
        CalibrationStrategyResolver.recommendedMethod(
            trackingMode: .barbellPlate,
            supportsLiDAR: true,
            userHeightCm: 175
        ) == .plateDiameter
    )
    #expect(
        CalibrationStrategyResolver.recommendedMethod(
            trackingMode: .barbellPlate,
            supportsLiDAR: false,
            userHeightCm: nil
        ) == .plateDiameter
    )
}

@Test func strategyResolverSelectsLiDAROrFallbacksForNonBarbellModes() {
    let modes: [TrackingMode] = [.dumbbellPose, .coremlObject, .manualObject]
    for mode in modes {
        // iPad Pro M2 (LiDAR available)
        #expect(
            CalibrationStrategyResolver.recommendedMethod(
                trackingMode: mode,
                supportsLiDAR: true,
                userHeightCm: 175
            ) == .lidarOneshot
        )
        // iPhone 11 (non-LiDAR) with user height set
        #expect(
            CalibrationStrategyResolver.recommendedMethod(
                trackingMode: mode,
                supportsLiDAR: false,
                userHeightCm: 175
            ) == .heightSkeleton
        )
        // iPhone 11 (non-LiDAR) without user height (or invalid <= 0)
        #expect(
            CalibrationStrategyResolver.recommendedMethod(
                trackingMode: mode,
                supportsLiDAR: false,
                userHeightCm: nil
            ) == .referenceLength
        )
        #expect(
            CalibrationStrategyResolver.recommendedMethod(
                trackingMode: mode,
                supportsLiDAR: false,
                userHeightCm: 0
            ) == .referenceLength
        )
    }
}

@Test func plateDiameterCalibratorComputesScaleAndRejectsInvalidInputs() throws {
    let olympic = try PlateDiameterCalibrator.calibrate(preset: .olympic450mm, detectedDiameterPx: 180)
    #expect(olympic.method == .plateDiameter)
    #expect(olympic.calibrationValueMm == 450.0)
    #expect(abs(olympic.metersPerPixel - 0.0025) < 1e-6)

    let bumper = try PlateDiameterCalibrator.calibrate(preset: .bumper350mm, detectedDiameterPx: 175)
    #expect(bumper.calibrationValueMm == 350.0)
    #expect(abs(bumper.metersPerPixel - 0.002) < 1e-6)

    let small = try PlateDiameterCalibrator.calibrate(preset: .small250mm, detectedDiameterPx: 125)
    #expect(small.calibrationValueMm == 250.0)
    #expect(abs(small.metersPerPixel - 0.002) < 1e-6)

    let custom = try PlateDiameterCalibrator.calibrate(preset: .custom(mm: 300), detectedDiameterPx: 150)
    #expect(custom.calibrationValueMm == 300.0)
    #expect(abs(custom.metersPerPixel - 0.002) < 1e-6)

    #expect(throws: CalibrationError.invalidScaleInput) {
        _ = try PlateDiameterCalibrator.calibrate(preset: .olympic450mm, detectedDiameterPx: 0)
    }
    #expect(throws: CalibrationError.invalidScaleInput) {
        _ = try PlateDiameterCalibrator.calibrate(preset: .custom(mm: -100), detectedDiameterPx: 150)
    }
}

@Test func oneShotLiDARMedianDepthRejectsBackgroundWallOutliers() throws {
    let median = OneShotLiDARCalibrator.medianDepth(from: [2.4, 2.42, 2.41, 4.9, 2.39])
    #expect(median != nil)
    #expect(abs((median ?? 0) - 2.41) < 1e-6)

    let evenMedian = OneShotLiDARCalibrator.medianDepth(from: [2.0, 2.4, 2.2, 6.0])
    #expect(abs((evenMedian ?? 0) - 2.3) < 1e-6)

    // Filters non-positive / non-finite values
    let filtered = OneShotLiDARCalibrator.medianDepth(from: [-1.0, 0.0, .nan, .infinity, 2.5, 2.6, 2.7])
    #expect(abs((filtered ?? 0) - 2.6) < 1e-6)
    #expect(OneShotLiDARCalibrator.medianDepth(from: [0.0, -0.5, .nan]) == nil)

    let result = try OneShotLiDARCalibrator.calibrationResult(
        depthSamples: [2.4, 2.42, 2.41, 4.9, 2.39],
        focalLengthPx: 1400.0
    )
    #expect(result.method == .lidarOneshot)
    #expect(abs((result.calibrationValueMm ?? 0) - 2410.0) < 1e-3)
    #expect(abs(result.metersPerPixel - (2.41 / 1400.0)) < 1e-7)

    #expect(throws: LiDARCalibrationError.noValidDepthSamples) {
        _ = try OneShotLiDARCalibrator.calibrationResult(depthSamples: [-1.0, .nan], focalLengthPx: 1400.0)
    }
}

@Test func athleteHeightAndReferenceLineCalibratorsWorkAndValidateInputs() throws {
    let heightResult = try AthleteHeightCalibrator.calibrate(userHeightCm: 175.0, skeletonPixelHeight: 1400.0)
    #expect(heightResult.method == .heightSkeleton)
    #expect(heightResult.calibrationValueMm == 1750.0)
    #expect(abs(heightResult.metersPerPixel - 0.00125) < 1e-6)

    #expect(throws: CalibrationError.invalidScaleInput) {
        _ = try AthleteHeightCalibrator.calibrate(userHeightCm: 0, skeletonPixelHeight: 1400)
    }

    let lineResult = try ReferenceLineCalibrator.calibrate(
        referenceMeters: 1.0,
        pointA: CGPoint(x: 100, y: 200),
        pointB: CGPoint(x: 400, y: 600) // 3-4-5 triangle -> 500 px
    )
    #expect(lineResult.method == .referenceLength)
    #expect(lineResult.calibrationValueMm == 1000.0)
    #expect(abs(lineResult.metersPerPixel - 0.002) < 1e-6)

    #expect(throws: CalibrationError.invalidScaleInput) {
        _ = try ReferenceLineCalibrator.calibrate(
            referenceMeters: 1.0,
            pointA: CGPoint(x: 100, y: 200),
            pointB: CGPoint(x: 100, y: 200)
        )
    }
}
