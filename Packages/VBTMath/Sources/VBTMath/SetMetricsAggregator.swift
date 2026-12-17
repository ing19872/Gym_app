import Foundation

/// Aggregated set-level velocity and range-of-motion metrics across non-excluded repetitions.
public struct SetMetricsSummary: Codable, Equatable, Hashable, Sendable {
    public let meanVelocityMps: Double
    public let peakVelocityMps: Double
    public let velocityLossPct: Double
    public let meanRomCm: Double
    public let includedRepCount: Int

    public init(
        meanVelocityMps: Double,
        peakVelocityMps: Double,
        velocityLossPct: Double,
        meanRomCm: Double,
        includedRepCount: Int
    ) {
        self.meanVelocityMps = meanVelocityMps
        self.peakVelocityMps = peakVelocityMps
        self.velocityLossPct = velocityLossPct
        self.meanRomCm = meanRomCm
        self.includedRepCount = includedRepCount
    }
}

/// Computes set-level VBT aggregates while supporting instant user exclusion of flagged repetitions.
public enum SetMetricsAggregator: Sendable {
    /// Summarises `reps`, omitting any repetition whose `repNumber` is contained in `excludedRepNumbers`
    /// or whose velocity/ROM metrics are non-finite. Returns `nil` when no valid included repetitions remain.
    public static func summarize(
        reps: [SegmentedRep],
        excludedRepNumbers: Set<Int>
    ) -> SetMetricsSummary? {
        let included = reps.filter { rep in
            !excludedRepNumbers.contains(rep.repNumber)
                && rep.meanVelocityMps.isFinite
                && rep.peakVelocityMps.isFinite
                && rep.romCm.isFinite
        }
        guard !included.isEmpty else {
            return nil
        }

        let count = Double(included.count)
        let meanVelocity = included.reduce(0.0) { $0 + $1.meanVelocityMps } / count
        let peakVelocity = included.map(\.peakVelocityMps).max() ?? 0.0
        let meanRom = included.reduce(0.0) { $0 + $1.romCm } / count

        let fastestMean = included.map(\.meanVelocityMps).max() ?? 0.0
        let slowestMean = max(0.0, included.map(\.meanVelocityMps).min() ?? 0.0)
        let velocityLossPct: Double
        if fastestMean > 0 {
            velocityLossPct = min(100.0, max(0.0, ((fastestMean - slowestMean) / fastestMean) * 100.0))
        } else {
            velocityLossPct = 0.0
        }

        return SetMetricsSummary(
            meanVelocityMps: meanVelocity,
            peakVelocityMps: peakVelocity,
            velocityLossPct: velocityLossPct,
            meanRomCm: meanRom,
            includedRepCount: included.count
        )
    }
}
