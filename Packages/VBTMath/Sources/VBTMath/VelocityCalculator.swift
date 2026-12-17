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
    /// and resultant (`hypot(vx, vy)`) velocity using a local symmetric least-squares slope
    /// (equivalent to a Savitzky-Golay first derivative on uniform timestamps, while remaining exact
    /// across dropped frames / non-uniform timestamps).
    public static func computeVelocity(
        from samples: [MetricTrackSample],
        smoothingWindow: Int = 9
    ) -> [VelocitySample] {
        let smoothed = TrajectorySmoother.smooth(samples, windowSize: smoothingWindow)
        guard !smoothed.isEmpty else { return [] }
        if smoothed.count == 1 {
            let s = smoothed[0]
            return [VelocitySample(timestampSec: s.timestampSec, xMeters: s.xMeters, yMeters: s.yMeters, vyMps: 0.0, resultantMps: 0.0)]
        }

        let n = smoothed.count
        // Scale derivative half-width gently with smoothing window (1 at window <= 7, 2 at 9, 3 at 15)
        // to prevent high-fps finite-difference jitter amplification without rounding peaks.
        let maxHalfWidth = max(1, min((smoothingWindow - 1) / 4, 3))
        var result: [VelocitySample] = []
        result.reserveCapacity(n)

        for i in 0..<n {
            let halfWidth = min(maxHalfWidth, min(i, n - 1 - i))
            let (vx, vy): (Double, Double)

            if halfWidth == 0 {
                // Boundary sample: one-sided finite difference.
                let prev = smoothed[max(0, i - 1)]
                let next = smoothed[min(n - 1, i + 1)]
                let dt = next.timestampSec - prev.timestampSec
                if dt.isFinite, dt > 1e-6 {
                    vx = (next.xMeters - prev.xMeters) / dt
                    vy = (next.yMeters - prev.yMeters) / dt
                } else {
                    vx = 0.0
                    vy = 0.0
                }
            } else {
                // Symmetric ordinary least-squares slope over [i - halfWidth ... i + halfWidth].
                let lo = i - halfWidth
                let hi = i + halfWidth
                let count = Double(hi - lo + 1)

                var meanT = 0.0
                var meanX = 0.0
                var meanY = 0.0
                for k in lo...hi {
                    meanT += smoothed[k].timestampSec
                    meanX += smoothed[k].xMeters
                    meanY += smoothed[k].yMeters
                }
                meanT /= count
                meanX /= count
                meanY /= count

                var sumTT = 0.0
                var sumTX = 0.0
                var sumTY = 0.0
                for k in lo...hi {
                    let dt = smoothed[k].timestampSec - meanT
                    sumTT += dt * dt
                    sumTX += dt * (smoothed[k].xMeters - meanX)
                    sumTY += dt * (smoothed[k].yMeters - meanY)
                }

                if sumTT.isFinite, sumTT > 1e-12 {
                    vx = sumTX / sumTT
                    vy = sumTY / sumTT
                } else {
                    vx = 0.0
                    vy = 0.0
                }
            }

            let safeVy = vy.isFinite ? vy : 0.0
            let resultant = hypot(vx, vy)
            let safeResultant = resultant.isFinite ? resultant : 0.0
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
