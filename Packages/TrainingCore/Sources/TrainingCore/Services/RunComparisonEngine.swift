//
//  RunComparisonEngine.swift
//  TrainingCore
//
//  Created by ing nongbualang on 17/12/2569 BE.
//

import Foundation

public enum RunComparisonEngine: Sendable {
    public static func sessionVolumeKg(sets: [LoggedSet]) -> Double {
        var totalVolumeKg = 0.0
        
        for set in sets {
            guard set.isCompleted,
                  let weight = set.weightValue,
                  weight.isFinite,
                  weight > 0,
                  let reps = set.repsCompleted,
                  reps > 0 else {
                continue
            }
            
            let baseKg = WeightMath.toKilograms(weight, unit: set.weightUnit)
            let loadKg = set.isPerHand ? baseKg * 2.0 : baseKg
            let effectiveReps = (set.repsScope == .each && !set.isPerHand) ? reps * 2 : reps
            
            totalVolumeKg += loadKg * Double(effectiveReps)
        }
        
        return totalVolumeKg
    }
    
    public static func velocityAtLoadDelta(
        current: [(weightKg: Double, meanVelocityMps: Double)],
        previous: [(weightKg: Double, meanVelocityMps: Double)],
        targetLoadKg: Double,
        toleranceFraction: Double = 0.05
    ) -> VelocityDeltaSummary? {
        guard targetLoadKg.isFinite,
              targetLoadKg > 0,
              toleranceFraction.isFinite,
              toleranceFraction >= 0 else {
            return nil
        }
        
        let tolerance = targetLoadKg * toleranceFraction
        
        guard let currentMean = averageVelocity(in: current, targetLoadKg: targetLoadKg, tolerance: tolerance),
              let previousMean = averageVelocity(in: previous, targetLoadKg: targetLoadKg, tolerance: tolerance) else {
            return nil
        }
        
        let deltaMps = currentMean - previousMean
        let percentChange = (deltaMps / previousMean) * 100.0
        
        let summaryText: String
        if abs(deltaMps) < 0.005 {
            summaryText = "0.00 m/s (0.0%) unchanged"
        } else {
            let direction = deltaMps > 0 ? "faster" : "slower"
            summaryText = String(format: "%+.2f m/s (%+.1f%%) %@", deltaMps, percentChange, direction)
        }
        
        
        return VelocityDeltaSummary(
            targetLoadKg: targetLoadKg,
            previousMeanMps: previousMean,
            currentMeanMps: currentMean,
            deltaMps: deltaMps,
            percentChange: percentChange,
            summaryText: summaryText
        )
    }
    
    public static func asymmetryPercentage(leftMeanMps: Double, rightMeanMps: Double) -> Double {
        guard leftMeanMps.isFinite,
              rightMeanMps.isFinite,
              leftMeanMps > 0,
              rightMeanMps > 0 else {
            return 0.0
        }
        
        return abs(leftMeanMps - rightMeanMps) / max(leftMeanMps, rightMeanMps) * 100.0
    }

    // MARK: - Private Helpers

    private static func averageVelocity(
        in samples: [(weightKg: Double, meanVelocityMps: Double)],
        targetLoadKg: Double,
        tolerance: Double
    ) -> Double? {
        let matching = samples.filter { sample in
            sample.weightKg.isFinite &&
            sample.weightKg > 0 &&
            sample.meanVelocityMps.isFinite &&
            sample.meanVelocityMps > 0 &&
            abs(sample.weightKg - targetLoadKg) <= tolerance
        }
         
        guard !matching.isEmpty else {
            return nil
        }

        let totalVelocity = matching.reduce(0.0) { $0 + $1.meanVelocityMps }
        return totalVelocity / Double(matching.count)
    }
}
