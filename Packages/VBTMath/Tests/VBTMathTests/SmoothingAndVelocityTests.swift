import Foundation
import Testing
@testable import VBTMath

@Test func suppressesJitterAt60FPSWhilePreservingPeakAndMeanVelocity() {
    // True trajectory: y(t) = 0.35 * (1 - cos(pi * t / 0.7)) for t in [0, 0.7]
    // True ROM = 0.70 m, duration = 0.70 s -> true mean velocity = 1.00 m/s, true peak velocity = pi/2 = 1.5708 m/s
    let fps = 60.0
    let duration = 0.70
    let count = Int(duration * fps) + 1
    let jitterMeters = 0.004 // ~2 px @ 0.002 m/px

    let noisySamples: [MetricTrackSample] = (0..<count).map { i in
        let t = Double(i) / fps
        let trueY = 0.35 * (1.0 - cos(.pi * t / duration))
        let noise = (i % 2 == 0) ? jitterMeters : -jitterMeters
        return MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: trueY + noise)
    }

    let velocities = VelocityCalculator.computeVelocity(from: noisySamples, smoothingWindow: 9)
    #expect(velocities.count == noisySamples.count)

    let peakVy = velocities.map(\.vyMps).max() ?? 0.0
    let meanVy = trapezoidalMeanVy(velocities)

    let truePeak = .pi * 0.35 / duration // ~1.5708 m/s
    #expect(abs(peakVy - truePeak) / truePeak < 0.03)
    #expect(abs(meanVy - 1.00) / 1.00 < 0.02)
}

@Test func suppressesJitterAt120FPSWhilePreservingPeakAndMeanVelocity() {
    let fps = 120.0
    let duration = 0.70
    let count = Int(duration * fps) + 1
    let jitterMeters = 0.004

    let noisySamples: [MetricTrackSample] = (0..<count).map { i in
        let t = Double(i) / fps
        let trueY = 0.35 * (1.0 - cos(.pi * t / duration))
        let noise = (i % 2 == 0) ? jitterMeters : -jitterMeters
        return MetricTrackSample(timestampSec: t, xMeters: 0.5, yMeters: trueY + noise)
    }

    let velocities = VelocityCalculator.computeVelocity(from: noisySamples, smoothingWindow: 15)
    let peakVy = velocities.map(\.vyMps).max() ?? 0.0
    let meanVy = trapezoidalMeanVy(velocities)

    let truePeak = .pi * 0.35 / duration
    #expect(abs(peakVy - truePeak) / truePeak < 0.03)
    #expect(abs(meanVy - 1.00) / 1.00 < 0.02)
}

@Test func handlesShortArraysAndDuplicateTimestampsSafely() {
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
