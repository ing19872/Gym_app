//
//  BackoffCalculator.swift
//  TrainingCore
//
//  Created by ing nongbualang on 17/12/2569 BE.
//

import Foundation

public enum BackoffCalculator: Sendable {
    public static func suggestedWeight(
        for prescription: SetPrescription,
        topSetWeight: Double?,
        topSetUnit: WeightUnit,
        estimated1RMKg: Double?,
        targetUnit: WeightUnit
    ) -> Double? {
        // 1. Unwrap and validate loadPercentage (must exist, be finite, and > 0)
        guard let percentage = prescription.loadPercentage,
              percentage.isFinite,
              percentage > 0 else {
            return nil
        }

        // 2. Compute base weight in targetUnit based on prescription type
        let baseInTargetUnit: Double
        switch prescription.loadPrescriptionType {
        case .manual:
            return nil
        case .percentTopSet:
            guard let topSetWeight,
                    topSetWeight.isFinite,
                    topSetWeight > 0 else {
                return nil
            }
            if topSetUnit == targetUnit {
                baseInTargetUnit = topSetWeight
            } else {
                let kg = WeightMath.toKilograms(topSetWeight, unit: topSetUnit)
                baseInTargetUnit = WeightMath.fromKilograms(kg, to: targetUnit)
            }
        case .percent1RM:
            guard let estimated1RMKg,
                  estimated1RMKg.isFinite,
                  estimated1RMKg > 0 else {
                return nil
            }
            baseInTargetUnit = WeightMath.fromKilograms(estimated1RMKg, to: targetUnit)
        }
        
        let rawWeight = baseInTargetUnit * (percentage / 100.00)
        return WeightMath.roundToGymIncrement(rawWeight, unit: targetUnit)
    }
}
