import Foundation
import Testing
@testable import VBTMath

/// Deterministic pseudo-random jitter in `[-amplitude, +amplitude]` that does NOT cancel under
/// central finite differences `(y[i+1] - y[i-1]) / (2 * dt)`.
private func deterministicJitter(count: Int, amplitude: Double, seed: UInt64 = 0x5EED_1234) -> [Double] {
    var state = seed
    return (0..<count).map { _ in
        state = state &* 6364136223846793005 &+ 1442695040888963407
        let unit = Double((state >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF) // [0, 1]
        return (unit * 2.0 - 1.0) * amplitude
    }
}

private func unsmoothedPeakCentralDiffVy(_ samples: [MetricTrackSample]) -> Double {
    guard samples.count >= 3 else { return 0.0 }
    var peak = -Double.infinity
    for i in 1..<(samples.count - 1) {
        let dt = samples[i + 1].timestampSec - samples[i - 1].timestampSec
        guard dt > 1e-6 else { continue }
        let vy = (samples[i + 1].yMeters - samples[i - 1].yMeters) / dt
        if vy > peak { peak = vy }
    }
    return peak
}

@Test func suppressesJitterAt60FPSWhilePreservingPeakAndMeanVelocity() {
    // True trajectory: y(t) = 0.35 * (1 - cos(pi * t / 0.7)) for t in [0, 0.7]
    // True ROM = 0.70 m, duration = 0.70 s -> true mean velocity = 1.00 m/s, true peak velocity = pi/2 = 1.5708 m/s
    let fps = 60.0
    let duration = 0.70
    let count = Int(duration * fps) + 1
    let jitterMeters = 0.004 // ~2 px @ 0.002 m/px
    let noise = deterministicJitter(count: count, amplitude: jitterMeters, seed: 60)

    let noisySamples: [MetricTrackSample] = (0..<count).map { i in
        let t = Double(i) / fps
        let trueY = 0.35 * (1.0 - cos(.pi * t / duration))
        return MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: trueY + noise[i])
    }

    let truePeak = .pi * 0.35 / duration // ~1.5708 m/s
    // Confirm the jitter genuinely corrupts unsmoothed central-difference peak velocity (> 3% error).
    let rawPeak = unsmoothedPeakCentralDiffVy(noisySamples)
    #expect(abs(rawPeak - truePeak) / truePeak > 0.03)

    let velocities = VelocityCalculator.computeVelocity(from: noisySamples, smoothingWindow: 9)
    #expect(velocities.count == noisySamples.count)

    let peakVy = velocities.map(\.vyMps).max() ?? 0.0
    let meanVy = trapezoidalMeanVy(velocities)

    #expect(abs(peakVy - truePeak) / truePeak < 0.03)
    #expect(abs(meanVy - 1.00) / 1.00 < 0.02)
}

@Test func suppressesJitterAt120FPSWhilePreservingPeakAndMeanVelocity() {
    let fps = 120.0
    let duration = 0.70
    let count = Int(duration * fps) + 1
    let jitterMeters = 0.004
    let noise = deterministicJitter(count: count, amplitude: jitterMeters, seed: 120)

    let noisySamples: [MetricTrackSample] = (0..<count).map { i in
        let t = Double(i) / fps
        let trueY = 0.35 * (1.0 - cos(.pi * t / duration))
        return MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: trueY + noise[i])
    }

    let truePeak = .pi * 0.35 / duration
    let rawPeak = unsmoothedPeakCentralDiffVy(noisySamples)
    #expect(abs(rawPeak - truePeak) / truePeak > 0.03)

    let velocities = VelocityCalculator.computeVelocity(from: noisySamples, smoothingWindow: 15)
    let peakVy = velocities.map(\.vyMps).max() ?? 0.0
    let meanVy = trapezoidalMeanVy(velocities)

    #expect(abs(peakVy - truePeak) / truePeak < 0.03)
    #expect(abs(meanVy - 1.00) / 1.00 < 0.02)
}

@Test func handlesShortArraysDuplicateTimestampsAndNonFiniteSamplesSafely() {
    #expect(VelocityCalculator.computeVelocity(from: []).isEmpty)

    let single = [MetricTrackSample(timestampSec: 0.0, xMeters: 0.0, yMeters: 1.0)]
    let singleOut = VelocityCalculator.computeVelocity(from: single)
    #expect(singleOut.count == 1)
    #expect(singleOut[0].vyMps == 0.0)
    #expect(singleOut[0].resultantMps == 0.0)

    let dupTimestamps = [
        MetricTrackSample(timestampSec: 1.0, xMeters: 0.0, yMeters: 0.5),
        MetricTrackSample(timestampSec: 1.0, xMeters: 0.0, yMeters: 0.6)
    ]
    let dupOut = VelocityCalculator.computeVelocity(from: dupTimestamps)
    #expect(dupOut.allSatisfy { $0.vyMps.isFinite && $0.resultantMps.isFinite })

    let withNaN: [MetricTrackSample] = (0..<12).map { i in
        let x: Double = (i == 5) ? .nan : 0.5
        let y: Double = (i == 5) ? .nan : 0.5 + 0.02 * Double(i)
        return MetricTrackSample(timestampSec: Double(i) / 60.0, xMeters: x, yMeters: y)
    }
    let smoothed = TrajectorySmoother.smooth(withNaN, windowSize: 9)
    #expect(smoothed.count == 11)
    #expect(smoothed.allSatisfy { $0.xMeters.isFinite && $0.yMeters.isFinite && $0.timestampSec.isFinite })
}

@Test func recommendedWindowScalesWithFrameRateAndComputesResultantSpeed() {
    #expect(TrajectorySmoother.recommendedWindow(fps: 30) == 5)
    #expect(TrajectorySmoother.recommendedWindow(fps: 60) == 9)
    #expect(TrajectorySmoother.recommendedWindow(fps: 120) == 15)

    // Constant diagonal velocity: vx = 0.6 m/s, vy = 0.8 m/s -> resultant = 1.0 m/s
    let samples = (0..<20).map { i in
        let t = Double(i) / 60.0
        return MetricTrackSample(timestampSec: t, xMeters: 0.6 * t, yMeters: 0.8 * t)
    }
    let velocities = VelocityCalculator.computeVelocity(from: samples, smoothingWindow: 6) // even window clamps to 5
    let mid = velocities[10]
    #expect(abs(mid.vyMps - 0.8) < 0.02)
    #expect(abs(mid.resultantMps - 1.0) < 0.02)
}

private func trapezoidalMeanVy(_ samples: [VelocitySample]) -> Double {
    guard samples.count >= 2 else { return samples.first?.vyMps ?? 0.0 }
    var area = 0.0
    for i in 1..<samples.count {
        let dt = samples[i].timestampSec - samples[i - 1].timestampSec
        area += 0.5 * (samples[i - 1].vyMps + samples[i].vyMps) * dt
    }
    let totalDuration = samples.last!.timestampSec - samples.first!.timestampSec
    return totalDuration > 0 ? area / totalDuration : 0.0
}
