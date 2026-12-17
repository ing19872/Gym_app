import Foundation

public struct VelocitySample: Codable, Equatable, Hashable, Sendable {
    public let timestampSec: Double
    public let xMeters: Double
    public let yMeters: Double
    public let vyMps: Double
    public let resultantMps: Double

    public init(
        timestampSec: Double,
        xMeters: Double,
        yMeters: Double,
        vyMps: Double,
        resultantMps: Double
    ) {
        self.timestampSec = timestampSec
        self.xMeters = xMeters
        self.yMeters = yMeters
        self.vyMps = vyMps
        self.resultantMps = resultantMps
    }
}

public enum VelocityCalculator: Sendable {
    /// Smooths metric positions with Savitzky-Golay and computes instantaneous vertical (`vyMps`)
    /// and resultant (`hypot(vx, vy)`) velocity using second-order central finite differences.
    public static func computeVelocity(
        from samples: [MetricTrackSample],
        smoothingWindow: Int = 9
    ) -> [VelocitySample] {
        guard !samples.isEmpty else { return [] }
        if samples.count == 1 {
            let s = samples[0]
            return [VelocitySample(timestampSec: s.timestampSec, xMeters: s.xMeters, yMeters: s.yMeters, vyMps: 0.0, resultantMps: 0.0)]
        }

        let smoothed = TrajectorySmoother.smooth(samples, windowSize: smoothingWindow)
        let n = smoothed.count
        var result: [VelocitySample] = []
        result.reserveCapacity(n)

        for i in 0..<n {
            let prev = smoothed[max(0, i - 1)]
            let next = smoothed[min(n - 1, i + 1)]
            let dt = next.timestampSec - prev.timestampSec

            let vx: Double
            let vy: Double
            if dt.isFinite, dt > 1e-6 {
                vx = (next.xMeters - prev.xMeters) / dt
                vy = (next.yMeters - prev.yMeters) / dt
            } else {
                vx = 0.0
                vy = 0.0
            }

            let safeVy = vy.isFinite ? vy : 0.0
            let safeResultant = hypot(vx, vy).isFinite ? hypot(vx, vy) : 0.0
            let current = smoothed[i]
            result.append(
                VelocitySample(
                    timestampSec: current.timestampSec,
                    xMeters: current.xMeters,
                    yMeters: current.yMeters,
                    vyMps: safeVy,
                    resultantMps: safeResultant
                )
            )
        }
        return result
    }
}
