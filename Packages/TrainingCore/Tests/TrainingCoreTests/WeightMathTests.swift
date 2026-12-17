import Testing
@testable import TrainingCore

@Test func convertsPoundsAndKilogramsAccurately() {
    let kg = WeightMath.toKilograms(225.0, unit: .lb)
    #expect(abs(kg - 102.05828325) < 0.0001)

    let backToLb = WeightMath.fromKilograms(kg, to: .lb)
    #expect(abs(backToLb - 225.0) < 0.0001)

    #expect(WeightMath.toKilograms(100.0, unit: .kg) == 100.0)
    #expect(WeightMath.fromKilograms(100.0, to: .kg) == 100.0)
}

@Test func roundsToStandardGymIncrements() {
    #expect(WeightMath.roundToGymIncrement(121.5, unit: .lb) == 122.5)
    #expect(WeightMath.roundToGymIncrement(121.25, unit: .lb) == 122.5)
    #expect(WeightMath.roundToGymIncrement(121.2, unit: .lb) == 120.0)
    #expect(WeightMath.roundToGymIncrement(87.4, unit: .kg) == 87.5)
    #expect(WeightMath.roundToGymIncrement(86.8, unit: .kg) == 86.25)
    #expect(WeightMath.roundToGymIncrement(0.0, unit: .lb) == 0.0)
    #expect(WeightMath.roundToGymIncrement(.nan, unit: .lb) == 0.0)
    #expect(WeightMath.roundToGymIncrement(.infinity, unit: .kg) == 0.0)

    let tinyNegative = WeightMath.roundToGymIncrement(-0.1, unit: .lb)
    #expect(tinyNegative == 0.0)
    #expect(tinyNegative.sign == .plus)
}

@Test func computesEpleyEstimated1RM() {
    #expect(abs(WeightMath.estimated1RM(weightKg: 100.0, reps: 1) - 100.0) < 0.001)
    #expect(abs(WeightMath.estimated1RM(weightKg: 100.0, reps: 5) - 116.6667) < 0.01)
    #expect(WeightMath.estimated1RM(weightKg: 100.0, reps: 0) == 0.0)
    #expect(WeightMath.estimated1RM(weightKg: 100.0, reps: -3) == 0.0)
    #expect(WeightMath.estimated1RM(weightKg: 0.0, reps: 5) == 0.0)
    #expect(WeightMath.estimated1RM(weightKg: -20.0, reps: 5) == 0.0)
    #expect(WeightMath.estimated1RM(weightKg: .infinity, reps: 5) == 0.0)
    #expect(WeightMath.estimated1RM(weightKg: .nan, reps: 5) == 0.0)
}
