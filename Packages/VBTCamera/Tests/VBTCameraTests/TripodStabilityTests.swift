import Foundation
import Testing
@testable import VBTCamera

@Test func portraitLevelDetectionRespectsThreeDegreeThreshold() {
    let monitor = TripodStabilityMonitor()

    // Exact upright portrait: gravity = (0, -1, 0) -> 0° tilt
    let upright = monitor.evaluate(gravityX: 0.0, gravityY: -1.0, gravityZ: 0.0, userAccelMagnitude: 0.0, isRecording: false)
    #expect(upright.isLevel == true)
    #expect(upright.tiltDegrees < 0.01)
    #expect(upright.tripodMovedWarning == false)

    // 2.5° forward/backward tilt -> still level (<= 3.0°)
    let rad25 = 2.5 * .pi / 180.0
    let slightTilt = monitor.evaluate(
        gravityX: 0.0,
        gravityY: -cos(rad25),
        gravityZ: sin(rad25),
        userAccelMagnitude: 0.0,
        isRecording: false
    )
    #expect(slightTilt.isLevel == true)
    #expect(abs(slightTilt.tiltDegrees - 2.5) < 0.1)

    // 4.5° tilt -> NOT level (> 3.0°)
    let rad45 = 4.5 * .pi / 180.0
    let tilted = monitor.evaluate(
        gravityX: sin(rad45),
        gravityY: -cos(rad45),
        gravityZ: 0.0,
        userAccelMagnitude: 0.0,
        isRecording: false
    )
    #expect(tilted.isLevel == false)
    #expect(abs(tilted.tiltDegrees - 4.5) < 0.1)
}

@Test func recordingImpulseLatchesTripodMovedWarningUntilReset() {
    let monitor = TripodStabilityMonitor()

    // Pre-recording movement (e.g. positioning tripod) must NOT latch warning
    let preRecord = monitor.evaluate(gravityX: 0.0, gravityY: -1.0, gravityZ: 0.0, userAccelMagnitude: 0.50, isRecording: false)
    #expect(preRecord.tripodMovedWarning == false)

    // Calm start of recording
    let calmStart = monitor.evaluate(gravityX: 0.0, gravityY: -1.0, gravityZ: 0.0, userAccelMagnitude: 0.02, isRecording: true)
    #expect(calmStart.tripodMovedWarning == false)

    // Tripod bumped during recording (> 0.18 G) -> latches warning = true
    let bumped = monitor.evaluate(gravityX: 0.0, gravityY: -1.0, gravityZ: 0.0, userAccelMagnitude: 0.25, isRecording: true)
    #expect(bumped.tripodMovedWarning == true)

    // Subsequent calm frames MUST stay latched true
    let laterCalm = monitor.evaluate(gravityX: 0.0, gravityY: -1.0, gravityZ: 0.0, userAccelMagnitude: 0.01, isRecording: true)
    #expect(laterCalm.tripodMovedWarning == true)

    // Resetting clears the latch
    monitor.resetWarning()
    let afterReset = monitor.evaluate(gravityX: 0.0, gravityY: -1.0, gravityZ: 0.0, userAccelMagnitude: 0.01, isRecording: false)
    #expect(afterReset.tripodMovedWarning == false)
}

@Test func captureFormatSelectorPrefers1080pAtTargetFPSAndFallsBackTo60FPS() {
    let formatsWith120 = [
        CaptureFormatCandidate(width: 1280, height: 720, maxFPS: 240),
        CaptureFormatCandidate(width: 1920, height: 1080, maxFPS: 60),
        CaptureFormatCandidate(width: 1920, height: 1080, maxFPS: 120),
        CaptureFormatCandidate(width: 3840, height: 2160, maxFPS: 60)
    ]

    let picked120 = CaptureFormatSelector.selectBestFormat(from: formatsWith120, targetFPS: 120)
    #expect(picked120 == CaptureFormatCandidate(width: 1920, height: 1080, maxFPS: 120))

    let picked60 = CaptureFormatSelector.selectBestFormat(from: formatsWith120, targetFPS: 60)
    #expect(picked60?.width == 1920 && picked60?.height == 1080 && (picked60?.maxFPS ?? 0) >= 60)

    // Device without 1080p120 (e.g. older format list) gracefully falls back to 1080p60 rather than 720p240
    let formatsWithout1080p120 = [
        CaptureFormatCandidate(width: 1280, height: 720, maxFPS: 120),
        CaptureFormatCandidate(width: 1920, height: 1080, maxFPS: 60)
    ]
    let fallback = CaptureFormatSelector.selectBestFormat(from: formatsWithout1080p120, targetFPS: 120)
    #expect(fallback == CaptureFormatCandidate(width: 1920, height: 1080, maxFPS: 60))
}
