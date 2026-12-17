import Foundation

public enum WeightMath: Sendable {
    public static let kilogramsPerPound: Double = 0.45359237

    public static func toKilograms(_ value: Double, unit: WeightUnit) -> Double {
        switch unit {
        case .lb:
            return value * kilogramsPerPound
        case .kg:
            return value
        }
    }

    public static func fromKilograms(_ kg: Double, to unit: WeightUnit) -> Double {
        switch unit {
        case .lb:
            return kg / kilogramsPerPound
        case .kg:
            return kg
        }
    }

    public static func roundToGymIncrement(_ value: Double, unit: WeightUnit) -> Double {
        guard value.isFinite else {
            return 0.0
        }
        let step: Double = switch unit {
        case .lb: 2.5
        case .kg: 1.25
        }
        let rounded = (value / step).rounded() * step
        return rounded == 0.0 ? 0.0 : rounded
    }

    public static func estimated1RM(weightKg: Double, reps: Int) -> Double {
        guard weightKg.isFinite, weightKg > 0, reps > 0 else {
            return 0.0
        }
        if reps == 1 {
            return weightKg
        }
        return weightKg * (1.0 + Double(reps) / 30.0)
    }
}
