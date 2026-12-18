import Foundation
import Testing
@testable import VBTMath

@Test func standardStrengthDetectsThreeSquatsAndRejectsWalkoutFidget() {
    let fps = 60.0
    var metric: [MetricTrackSample] = []
    var t = 0.0

    func appendHold(y: Double, duration: Double) {
        let steps = Int(duration * fps)
        for _ in 0..<steps {
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    func appendCosineMove(from y0: Double, to y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let y = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5 + 0.01 * sin(.pi * phase), yMeters: y))
            t += 1.0 / fps
        }
    }

    // 8 cm walk-out fidget (< 15 cm minRom) — must be rejected
    appendHold(y: 1.40, duration: 0.3)
    appendCosineMove(from: 1.40, to: 1.48, duration: 0.35)
    appendCosineMove(from: 1.48, to: 1.40, duration: 0.35)
    appendHold(y: 1.40, duration: 0.3)

    // 3 squats: 0.65 m ROM, progressive fatigue (0.65 s -> 0.75 s -> 0.90 s concentric)
    // True mean velocities: 1.00 m/s, 0.867 m/s, 0.722 m/s
    let concentricDurations = [0.65, 0.75, 0.90]
    for concDur in concentricDurations {
        appendCosineMove(from: 1.40, to: 0.75, duration: 1.10) // eccentric descent
        appendCosineMove(from: 0.75, to: 1.40, duration: concDur) // concentric drive
        appendHold(y: 1.40, duration: 0.40)
    }

    let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: 9)
    let reps = RepSegmenter.segment(samples: velocities, profile: .standardStrength, minRomMeters: 0.15)

    #expect(reps.count == 3)
    #expect(reps.map(\.repNumber) == [1, 2, 3])
    #expect(abs(reps[0].romCm - 65.0) < 3.0)
    #expect(abs(reps[0].meanVelocityMps - 1.00) < 0.08)
    #expect(reps[0].meanVelocityMps > reps[1].meanVelocityMps)
    #expect(reps[1].meanVelocityMps > reps[2].meanVelocityMps)
    #expect(reps.allSatisfy { $0.eccentricDurationMs > 800 && $0.concentricDurationMs > 500 })
    #expect(reps.allSatisfy { !$0.barPath.isEmpty && $0.barPath.count <= 60 })

    let summary = SetMetricsAggregator.summarize(reps: reps, excludedRepNumbers: [])
    #expect(summary?.includedRepCount == 3)
    #expect((summary?.velocityLossPct ?? 0) > 20.0)
}

@Test func olympicPullSegmentsHangPowerCleanWithoutDoubleCountingCatchStandUp() {
    let fps = 120.0
    var metric: [MetricTrackSample] = []
    var t = 0.0

    func appendHold(y: Double, duration: Double) {
        let steps = Int(duration * fps)
        for _ in 0..<steps {
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    func appendCosineMove(from y0: Double, to y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let y = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    // Two Hang Power Clean reps:
    // Hang (0.70 m) -> Explosive pull (+0.75 m to 1.45 m in 0.55 s => ~1.36 m/s mean, ~2.14 m/s peak)
    // -> Catch dip (-0.18 m to 1.27 m) -> Recovery stand-up (+0.25 m to 1.52 m in 0.55 s => ~0.45 m/s)
    // -> Return bar to hang (0.70 m)
    for _ in 0..<2 {
        appendHold(y: 0.70, duration: 0.30)
        appendCosineMove(from: 0.70, to: 1.45, duration: 0.55) // Explosive pull
        appendCosineMove(from: 1.45, to: 1.27, duration: 0.20) // Catch dip
        appendCosineMove(from: 1.27, to: 1.52, duration: 0.55) // Stand-up (must NOT be counted as a 2nd rep!)
        appendHold(y: 1.52, duration: 0.25)
        appendCosineMove(from: 1.52, to: 0.70, duration: 0.80) // Return to hang
    }
    appendHold(y: 0.70, duration: 0.25)

    let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: 15)
    let reps = RepSegmenter.segment(samples: velocities, profile: .olympicPull, minRomMeters: 0.15)

    #expect(reps.count == 2)
    #expect(abs(reps[0].romCm - 75.0) < 4.0)
    #expect(abs(reps[0].meanVelocityMps - 1.36) < 0.12)
    #expect(reps[0].peakVelocityMps > 1.80)
}

@Test func jumpProfileHandlesDropBoxJumpStepOffAndElevatedBoxLanding() {
    let fps = 120.0
    var metric: [MetricTrackSample] = []
    var t = 0.0

    func appendHold(y: Double, duration: Double) {
        let steps = Int(duration * fps)
        for _ in 0..<steps {
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    func appendCosineMove(from y0: Double, to y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let y = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    // Standing on drop box (1.20 m) -> Step-off drop to floor dip (0.80 m, -0.40 m)
    // -> Explosive jump propulsion to apex (1.35 m, +0.55 m in 0.42 s => ~1.31 m/s mean)
    // -> Land on elevated box (1.25 m) with tiny landing settle bounce (1.21 m -> 1.25 m)
    appendHold(y: 1.20, duration: 0.30)
    appendCosineMove(from: 1.20, to: 0.80, duration: 0.35) // step-off drop + braking
    appendCosineMove(from: 0.80, to: 1.35, duration: 0.42) // explosive propulsion + flight to apex
    appendCosineMove(from: 1.35, to: 1.21, duration: 0.18) // land on elevated box
    appendCosineMove(from: 1.21, to: 1.25, duration: 0.20) // tiny landing settle (4 cm, must NOT count)
    appendHold(y: 1.25, duration: 0.40)

    let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: 15)
    let reps = RepSegmenter.segment(samples: velocities, profile: .jump, minRomMeters: 0.15)

    #expect(reps.count == 1)
    #expect(abs(reps[0].romCm - 55.0) < 4.0)
    #expect(abs(reps[0].meanVelocityMps - 1.31) < 0.12)
    #expect(reps[0].peakVelocityMps > 1.70)
}

@Test func setMetricsAggregatorExcludesFlaggedRepsCleanly() {
    let reps = [
        SegmentedRep(repNumber: 1, startTimestampSec: 0, peakTimestampSec: 0.2, endTimestampSec: 0.5, meanVelocityMps: 0.40, peakVelocityMps: 0.55, romCm: 18, concentricDurationMs: 500, eccentricDurationMs: 0, barPath: []),
        SegmentedRep(repNumber: 2, startTimestampSec: 2, peakTimestampSec: 2.3, endTimestampSec: 2.7, meanVelocityMps: 0.90, peakVelocityMps: 1.25, romCm: 65, concentricDurationMs: 700, eccentricDurationMs: 1000, barPath: []),
        SegmentedRep(repNumber: 3, startTimestampSec: 4, peakTimestampSec: 4.4, endTimestampSec: 4.9, meanVelocityMps: 0.81, peakVelocityMps: 1.15, romCm: 63, concentricDurationMs: 900, eccentricDurationMs: 1100, barPath: [])
    ]

    let filtered = SetMetricsAggregator.summarize(reps: reps, excludedRepNumbers: [1])
    #expect(filtered?.includedRepCount == 2)
    #expect(abs((filtered?.meanVelocityMps ?? 0) - 0.855) < 0.001)
    #expect(abs((filtered?.peakVelocityMps ?? 0) - 1.25) < 0.001)
    #expect(abs((filtered?.velocityLossPct ?? 0) - 10.0) < 0.01)
    #expect(abs((filtered?.meanRomCm ?? 0) - 64.0) < 0.01)

    #expect(SetMetricsAggregator.summarize(reps: reps, excludedRepNumbers: [1, 2, 3]) == nil)
}

@Test func standardStrengthPreservesEccentricDurationAcrossBottomPause() {
    let fps = 60.0
    var metric: [MetricTrackSample] = []
    var t = 0.0

    func appendHold(y: Double, duration: Double) {
        let steps = Int(duration * fps)
        for _ in 0..<steps {
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    func appendCosineMove(from y0: Double, to y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let y = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    // GPP Day 1 Eccentric Goblet Squat: 5 s down, 3 s bottom pause, explosive 0.60 s up
    appendHold(y: 1.40, duration: 0.30)
    appendCosineMove(from: 1.40, to: 0.75, duration: 5.00)
    appendHold(y: 0.75, duration: 3.00)
    appendCosineMove(from: 0.75, to: 1.40, duration: 0.60)
    appendHold(y: 1.40, duration: 0.40)

    let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: 9)
    let reps = RepSegmenter.segment(samples: velocities, profile: .standardStrength, minRomMeters: 0.15)

    #expect(reps.count == 1)
    #expect(abs(reps[0].romCm - 65.0) < 3.0)
    #expect(reps[0].eccentricDurationMs >= 3800 && reps[0].eccentricDurationMs <= 5300)
    #expect(reps[0].concentricDurationMs >= 500 && reps[0].concentricDurationMs <= 700)
}

@Test func jumpProfileSegmentsContinuousDeepSquatPogos() {
    let fps = 120.0
    var metric: [MetricTrackSample] = []
    var t = 0.0

    func appendHold(y: Double, duration: Double) {
        let steps = Int(duration * fps)
        for _ in 0..<steps {
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    func appendCosineMove(from y0: Double, to y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let y = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    appendHold(y: 0.90, duration: 0.25)
    appendCosineMove(from: 0.90, to: 0.70, duration: 0.25) // initial dip
    for _ in 0..<4 {
        appendCosineMove(from: 0.70, to: 1.10, duration: 0.32) // explosive rebound (+0.40 m, ~1.25 m/s mean, ~1.96 m/s peak)
        appendCosineMove(from: 1.10, to: 0.70, duration: 0.32) // immediate landing descent with no pause
    }
    appendHold(y: 0.70, duration: 0.30)

    let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: 15)
    let reps = RepSegmenter.segment(samples: velocities, profile: .jump, minRomMeters: 0.15)

    #expect(reps.count == 4)
    #expect(reps.map(\.repNumber) == [1, 2, 3, 4])
    #expect(reps.allSatisfy { abs($0.romCm - 40.0) < 4.0 })
}

@Test func segmentHandlesEmptyShortAndInvalidMinRomInputsSafely() {
    #expect(RepSegmenter.segment(samples: [], profile: .standardStrength).isEmpty)
    let one = [VelocitySample(timestampSec: 0, xMeters: 0, yMeters: 1.0, vyMps: 0.5, resultantMps: 0.5)]
    #expect(RepSegmenter.segment(samples: one, profile: .olympicPull).isEmpty)

    let two = [
        VelocitySample(timestampSec: 0, xMeters: 0, yMeters: 1.0, vyMps: 1.0, resultantMps: 1.0),
        VelocitySample(timestampSec: 0.5, xMeters: 0, yMeters: 1.5, vyMps: 0.0, resultantMps: 0.0)
    ]
    #expect(RepSegmenter.segment(samples: two, profile: .standardStrength, minRomMeters: 0).isEmpty)
    #expect(RepSegmenter.segment(samples: two, profile: .standardStrength, minRomMeters: .nan).isEmpty)
}

@Test func olympicPullHandlesDeepSquatCatchWithoutDoubleCountingStandUp() {
    let fps = 120.0
    var metric: [MetricTrackSample] = []
    var t = 0.0

    func appendHold(y: Double, duration: Double) {
        for _ in 0..<Int(duration * fps) {
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    func appendCosineMove(from y0: Double, to y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let y = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    // Two Full Hang Cleans with DEEP squat catch below old pullStartY + 0.35*rom (0.978 m):
    // Hang (0.75 m) -> Pull to 1.40 m (+0.65 m, 0.45 s) -> Deep catch dip to 0.85 m (0.25 s)
    // -> Brisk recovery stand-up 0.85 -> 1.50 m (+0.65 m, 0.70 s, peak ~1.46 m/s) -> Lower to hang 0.75 m
    for _ in 0..<2 {
        appendHold(y: 0.75, duration: 0.30)
        appendCosineMove(from: 0.75, to: 1.40, duration: 0.45) // Explosive pull
        appendCosineMove(from: 1.40, to: 0.85, duration: 0.25) // Deep squat catch
        appendCosineMove(from: 0.85, to: 1.50, duration: 0.70) // Brisk front-squat stand-up (MUST be ignored!)
        appendHold(y: 1.50, duration: 0.25)
        appendCosineMove(from: 1.50, to: 0.75, duration: 0.75) // Return to hang
    }
    appendHold(y: 0.75, duration: 0.25)

    let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: 15)
    let reps = RepSegmenter.segment(samples: velocities, profile: .olympicPull, minRomMeters: 0.15)

    #expect(reps.count == 2)
    #expect(reps.allSatisfy { abs($0.romCm - 65.0) < 4.0 })
    #expect(reps.allSatisfy { $0.meanVelocityMps > 1.30 })
}

@Test func olympicPullDoesNotLockOutAfterFloorToHangPickupAndRejectsSlowPulls() throws {
    let fps = 120.0
    var metric: [MetricTrackSample] = []
    var t = 0.0

    func appendHold(y: Double, duration: Double) {
        for _ in 0..<Int(duration * fps) {
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    func appendCosineMove(from y0: Double, to y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let y = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    // Brisk floor-to-hang pickup (0.225 m -> 0.85 m in 0.75 s, peak ~1.31 m/s) followed by pause at hang
    appendHold(y: 0.225, duration: 0.25)
    appendCosineMove(from: 0.225, to: 0.85, duration: 0.75)
    appendHold(y: 0.85, duration: 0.40)

    // Slow bar adjustment (0.85 -> 1.05 in 0.80 s, peak ~0.39 m/s < 0.70) — must be rejected
    appendCosineMove(from: 0.85, to: 1.05, duration: 0.80)
    appendCosineMove(from: 1.05, to: 0.85, duration: 0.50)
    appendHold(y: 0.85, duration: 0.25)

    // Actual Hang Power Clean rep (0.85 m -> 1.55 m in 0.50 s) — must NOT be locked out!
    appendCosineMove(from: 0.85, to: 1.55, duration: 0.50)
    appendCosineMove(from: 1.55, to: 1.38, duration: 0.20)
    appendCosineMove(from: 1.38, to: 1.58, duration: 0.50)
    appendHold(y: 1.58, duration: 0.30)

    let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: 15)
    let reps = RepSegmenter.segment(samples: velocities, profile: .olympicPull, minRomMeters: 0.15)

    // Floor pickup + 1 hang power clean = 2 explosive pulls (slow adjustment rejected, hang clean NOT locked out).
    try #require(reps.count == 2)
    #expect(abs(reps[1].romCm - 70.0) < 4.0)
}

@Test func jumpProfileRejectsSlowBoxStepUpAndResetsDescendingAcrossWalkPause() throws {
    let fps = 120.0
    var metric: [MetricTrackSample] = []
    var t = 0.0

    func appendHold(y: Double, duration: Double) {
        for _ in 0..<Int(duration * fps) {
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    func appendCosineMove(from y0: Double, to y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let y = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: y))
            t += 1.0 / fps
        }
    }

    // Athlete bends down to grab dumbbells, waits 2 seconds, then stands up slowly (must NOT count as jump
    // and must NOT leak 2,000 ms into the subsequent jump's eccentricDurationMs).
    appendHold(y: 1.00, duration: 0.25)
    appendCosineMove(from: 1.00, to: 0.55, duration: 0.60) // bend down
    appendHold(y: 0.55, duration: 2.00)                     // grab dumbbells & adjust
    appendCosineMove(from: 0.55, to: 1.00, duration: 1.00) // slow stand-up (peak ~0.71 m/s < 1.0 m/s)
    appendHold(y: 1.00, duration: 0.40)

    // Real countermovement jump: quick dip 0.25 s + explosive propulsion +0.50 m in 0.38 s (peak ~2.07 m/s)
    appendCosineMove(from: 1.00, to: 0.75, duration: 0.25)
    appendCosineMove(from: 0.75, to: 1.25, duration: 0.38)
    appendCosineMove(from: 1.25, to: 1.15, duration: 0.20)
    appendHold(y: 1.15, duration: 0.40)

    // Slow step-up onto a 40 cm box (peak ~0.79 m/s < 1.0 m/s) — must NOT count as a jump
    appendCosineMove(from: 1.15, to: 1.55, duration: 0.80)
    appendHold(y: 1.55, duration: 0.30)

    let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: 15)
    let reps = RepSegmenter.segment(samples: velocities, profile: .jump, minRomMeters: 0.15)

    try #require(reps.count == 1)
    #expect(abs(reps[0].romCm - 50.0) < 4.0)
    #expect(reps[0].eccentricDurationMs < 500)
}

@Test func fullNoisyPipelineFromPixelsToSegmentedRepsSurvivesJitterAndNaN() throws {
    let fps = 60.0
    let frameHeightPx = 1920.0
    let mpp = try ScaleCalibrator.metersPerPixel(plateDiameterMeters: 0.450, detectedDiameterPx: 225.0) // 0.002 m/px
    var raw: [RawTrackSample] = []
    var t = 0.0
    var state: UInt64 = 0xCAFE_BABE

    func nextJitterPx() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        let unit = Double((state >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
        return (unit * 2.0 - 1.0) * 2.0 // ±2 px
    }

    func appendMove(fromMeters y0: Double, toMeters y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let yM = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            let yPx = frameHeightPx - (yM / mpp) + nextJitterPx()
            raw.append(RawTrackSample(timestampSec: t, xPx: 540 + nextJitterPx(), yPx: yPx, confidence: 0.95))
            t += 1.0 / fps
        }
    }

    appendMove(fromMeters: 1.40, toMeters: 1.40, duration: 0.30)
    appendMove(fromMeters: 1.40, toMeters: 0.75, duration: 1.00)
    // Inject a corrupted NaN detection frame mid-set
    raw.append(RawTrackSample(timestampSec: t, xPx: .nan, yPx: .nan, confidence: 0.0))
    t += 1.0 / fps
    appendMove(fromMeters: 0.75, toMeters: 1.40, duration: 0.65)
    appendMove(fromMeters: 1.40, toMeters: 1.40, duration: 0.35)

    let metric = ScaleCalibrator.convertToMetric(samples: raw, metersPerPixel: mpp, frameHeightPx: frameHeightPx)
    let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: TrajectorySmoother.recommendedWindow(fps: 60))
    let reps = RepSegmenter.segment(samples: velocities, profile: .standardStrength, minRomMeters: 0.15)

    try #require(reps.count == 1)
    #expect(abs(reps[0].romCm - 65.0) < 4.0)
    #expect(abs(reps[0].meanVelocityMps - 1.00) < 0.08)
    // Verify barPath is JSON-encodable (no NaN/Infinity leaked).
    let encoded = try JSONEncoder().encode(reps[0].barPath)
    #expect(!encoded.isEmpty)
}

@Test func standardStrengthHandlesConcentricOnlyDeadliftBarPathCapAndTimestampOrdering() {
    let fps = 120.0
    var metric: [MetricTrackSample] = []
    var t = 0.0

    // Concentric-only deadlift ending at EOF (no eccentric descent, > 60 samples in concentric phase -> tests downsampling to 60)
    for _ in 0..<Int(0.25 * fps) {
        metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: 0.225))
        t += 1.0 / fps
    }
    let steps = Int(0.85 * fps) // 102 samples (> 60)
    for i in 1...steps {
        let phase = Double(i) / Double(steps)
        let y = 0.225 + 0.60 * 0.5 * (1.0 - cos(.pi * phase))
        metric.append(MetricTrackSample(timestampSec: t, xMeters: 0.5 + 0.02 * phase, yMeters: y))
        t += 1.0 / fps
    }

    let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: 15)
    let reps = RepSegmenter.segment(samples: velocities, profile: .standardStrength, minRomMeters: 0.15)

    #expect(reps.count == 1)
    #expect(reps[0].eccentricDurationMs == 0)
    #expect(reps[0].barPath.count == 60)
    #expect(reps[0].startTimestampSec <= reps[0].peakTimestampSec)
    #expect(reps[0].peakTimestampSec <= reps[0].endTimestampSec)
    #expect(abs((reps[0].barPath.last?.yMeters ?? 0) - (reps[0].barPath.first?.yMeters ?? 0) - (reps[0].romCm / 100.0)) < 1e-6)
}

@Test func setMetricsAggregatorHandlesSingleRepAndNonFiniteValuesSafely() {
    let single = [
        SegmentedRep(repNumber: 1, startTimestampSec: 0, peakTimestampSec: 0.3, endTimestampSec: 0.6, meanVelocityMps: 0.85, peakVelocityMps: 1.20, romCm: 60, concentricDurationMs: 600, eccentricDurationMs: 900, barPath: [])
    ]
    let summary = SetMetricsAggregator.summarize(reps: single, excludedRepNumbers: [])
    #expect(summary?.includedRepCount == 1)
    #expect(summary?.velocityLossPct == 0.0)

    let corrupted = [
        SegmentedRep(repNumber: 1, startTimestampSec: 0, peakTimestampSec: 0.3, endTimestampSec: 0.6, meanVelocityMps: .nan, peakVelocityMps: 1.20, romCm: 60, concentricDurationMs: 600, eccentricDurationMs: 900, barPath: []),
        SegmentedRep(repNumber: 2, startTimestampSec: 2, peakTimestampSec: 2.3, endTimestampSec: 2.6, meanVelocityMps: 0.80, peakVelocityMps: 1.10, romCm: 58, concentricDurationMs: 600, eccentricDurationMs: 900, barPath: [])
    ]
    let cleaned = SetMetricsAggregator.summarize(reps: corrupted, excludedRepNumbers: [])
    #expect(cleaned?.includedRepCount == 1)
    #expect(cleaned?.meanVelocityMps == 0.80)
    #expect(cleaned?.velocityLossPct == 0.0)
}

@Test func setMetricsAggregatorReportsZeroVelocityLossWhenFinalRepIsFastest() {
    let ascending = [
        SegmentedRep(repNumber: 1, startTimestampSec: 0, peakTimestampSec: 0.3, endTimestampSec: 0.6, meanVelocityMps: 1.03, peakVelocityMps: 1.40, romCm: 62, concentricDurationMs: 600, eccentricDurationMs: 900, barPath: []),
        SegmentedRep(repNumber: 6, startTimestampSec: 10, peakTimestampSec: 10.2, endTimestampSec: 10.5, meanVelocityMps: 1.65, peakVelocityMps: 2.05, romCm: 65, concentricDurationMs: 500, eccentricDurationMs: 850, barPath: [])
    ]
    let ascendingSummary = SetMetricsAggregator.summarize(reps: ascending, excludedRepNumbers: [])
    #expect(ascendingSummary?.velocityLossPct == 0.0)

    let declining = [
        SegmentedRep(repNumber: 1, startTimestampSec: 0, peakTimestampSec: 0.3, endTimestampSec: 0.6, meanVelocityMps: 1.00, peakVelocityMps: 1.30, romCm: 60, concentricDurationMs: 600, eccentricDurationMs: 900, barPath: []),
        SegmentedRep(repNumber: 2, startTimestampSec: 2, peakTimestampSec: 2.3, endTimestampSec: 2.6, meanVelocityMps: 1.10, peakVelocityMps: 1.45, romCm: 61, concentricDurationMs: 550, eccentricDurationMs: 850, barPath: []),
        SegmentedRep(repNumber: 3, startTimestampSec: 4, peakTimestampSec: 4.3, endTimestampSec: 4.7, meanVelocityMps: 0.88, peakVelocityMps: 1.15, romCm: 59, concentricDurationMs: 680, eccentricDurationMs: 920, barPath: [])
    ]
    let decliningSummary = SetMetricsAggregator.summarize(reps: declining, excludedRepNumbers: [])
    #expect(abs((decliningSummary?.velocityLossPct ?? 0) - 20.0) < 0.001)
}
