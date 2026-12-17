import CoreGraphics
import CoreVideo
import Foundation
import Testing
import VBTMath
@testable import VBTCamera

private final class MockDelayTracker: TargetTracker, @unchecked Sendable {
    private let delayNs: UInt64
    private let lock = NSLock()
    private var callCount = 0

    init(delayMs: UInt64) {
        self.delayNs = delayMs * 1_000_000
    }

    func process(pixelBuffer: CVPixelBuffer, timestampSec: Double) -> RawTrackSample? {
        if delayNs > 0 {
            usleep(useconds_t(delayNs / 1_000))
        }
        lock.lock()
        callCount += 1
        lock.unlock()
        return RawTrackSample(timestampSec: timestampSec, xPx: 540, yPx: 960, confidence: 0.95)
    }

    func reset() {
        lock.lock()
        callCount = 0
        lock.unlock()
    }
}

private func makeDummyPixelBuffer(width: Int = 64, height: Int = 64) throws -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    let status = CVPixelBufferCreate(
        kCFAllocatorDefault,
        width,
        height,
        kCVPixelFormatType_32BGRA,
        nil,
        &buffer
    )
    return try #require(status == kCVReturnSuccess ? buffer : nil)
}

@Test func slowTrackerAt120FPSSkipsFramesCleanlyAndFlagsPostStopRefinement() async throws {
    let tracker = MockDelayTracker(delayMs: 15)
    let processor = LiveSessionProcessor(
        tracker: tracker,
        metersPerPixel: 0.002,
        frameHeightPx: 1920,
        profile: .standardStrength
    )

    let pixelBuffer = try makeDummyPixelBuffer()
    for i in 0..<15 {
        processor.submitFrame(pixelBuffer: pixelBuffer, timestampSec: Double(i) / 120.0)
        try await Task.sleep(for: .milliseconds(8))
    }
    await processor.waitUntilIdle()

    #expect(processor.skippedLiveFrameCount > 0)
    #expect(processor.needsPostStopRefinement == true)
    #expect(processor.processedFrameCount < 15)
    #expect(processor.processedFrameCount >= 1)
}

@Test func fastTrackerProcessesAllFramesWithZeroSkipsAndNoRefinementNeeded() async throws {
    let tracker = MockDelayTracker(delayMs: 1)
    let processor = LiveSessionProcessor(
        tracker: tracker,
        metersPerPixel: 0.002,
        frameHeightPx: 1920,
        profile: .standardStrength
    )

    let pixelBuffer = try makeDummyPixelBuffer()
    for i in 0..<8 {
        processor.submitFrame(pixelBuffer: pixelBuffer, timestampSec: Double(i) / 60.0)
        try await Task.sleep(for: .milliseconds(17))
    }
    await processor.waitUntilIdle()

    #expect(processor.skippedLiveFrameCount == 0)
    #expect(processor.needsPostStopRefinement == false)
    #expect(processor.processedFrameCount == 8)
}

@Test func coreMLTrackerKeepsCentroidLockInsteadOfJumpingToBackgroundWeightHorn() throws {
    let lastCentroid = CGPoint(x: 500, y: 900)
    let activeMovingPlate = EquipmentDetection(
        label: "barbell_plate",
        centerPx: CGPoint(x: 505, y: 860), // 40.3 px away
        confidence: 0.82,
        boundingBoxPx: CGRect(x: 415, y: 770, width: 180, height: 180)
    )
    let staticBackgroundPlate = EquipmentDetection(
        label: "barbell_plate",
        centerPx: CGPoint(x: 920, y: 400), // 652.7 px away
        confidence: 0.95,
        boundingBoxPx: CGRect(x: 840, y: 320, width: 160, height: 160)
    )

    let chosen = CoreMLEquipmentTracker.selectBestDetection(
        from: [staticBackgroundPlate, activeMovingPlate],
        allowedLabels: ["barbell_plate"],
        lastCentroidPx: lastCentroid,
        minConfidence: 0.35,
        maxJumpPx: 160.0
    )
    #expect(chosen == activeMovingPlate)

    // When only a distant background plate (> maxJumpPx) is visible, do not jump track lock.
    let lostTrack = CoreMLEquipmentTracker.selectBestDetection(
        from: [staticBackgroundPlate],
        allowedLabels: ["barbell_plate"],
        lastCentroidPx: lastCentroid,
        minConfidence: 0.35,
        maxJumpPx: 160.0
    )
    #expect(lostTrack == nil)
}

@Test func offlineVideoRefinerSegmentsFullRateRawSamplesIntoRepsAndSummary() throws {
    let fps = 120.0
    let frameHeightPx = 1920.0
    let mpp = 0.002 // 1 m = 500 px
    var raw: [RawTrackSample] = []
    var t = 0.0

    func appendMove(fromMeters y0: Double, toMeters y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let yM = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            let yPx = frameHeightPx - (yM / mpp)
            raw.append(RawTrackSample(timestampSec: t, xPx: 540, yPx: yPx, confidence: 0.95))
            t += 1.0 / fps
        }
    }

    appendMove(fromMeters: 1.40, toMeters: 1.40, duration: 0.25)
    for _ in 0..<2 {
        appendMove(fromMeters: 1.40, toMeters: 0.75, duration: 0.90)
        appendMove(fromMeters: 0.75, toMeters: 1.40, duration: 0.65)
        appendMove(fromMeters: 1.40, toMeters: 1.40, duration: 0.30)
    }

    let result = OfflineVideoRefiner.refineSamples(
        rawSamples: raw,
        metersPerPixel: mpp,
        frameHeightPx: frameHeightPx,
        profile: .standardStrength,
        smoothingWindow: 15,
        minRomMeters: 0.15
    )

    #expect(result.rawSamples.count == raw.count)
    #expect(result.reps.count == 2)
    #expect(result.summary?.includedRepCount == 2)
    #expect(abs((result.summary?.meanRomCm ?? 0) - 65.0) < 3.0)
}
