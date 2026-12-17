import Foundation
import Testing
@testable import TrainingCore

@Test func computesNormalizedVolumeAcrossMixedUnitsAndPerHandLoads() {
    let sessionId = UUID()
    let exerciseId = UUID()

    let sets = [
        LoggedSet(
            workoutSessionId: sessionId,
            exerciseId: exerciseId,
            blockLabel: "A",
            exerciseOrder: 0,
            setNumber: 1,
            weightValue: 100.0,
            weightUnit: .lb,
            isPerHand: false,
            repsCompleted: 5,
            repsScope: .total,
            isCompleted: true
        ),
        LoggedSet(
            workoutSessionId: sessionId,
            exerciseId: exerciseId,
            blockLabel: "B",
            exerciseOrder: 0,
            setNumber: 1,
            weightValue: 20.0,
            weightUnit: .kg,
            isPerHand: true,
            repsCompleted: 5,
            repsScope: .total,
            isCompleted: true
        ),
        LoggedSet(
            workoutSessionId: sessionId,
            exerciseId: exerciseId,
            blockLabel: "C",
            exerciseOrder: 0,
            setNumber: 1,
            weightValue: 20.0,
            weightUnit: .kg,
            isPerHand: false,
            repsCompleted: 5,
            repsScope: .each,
            isCompleted: true
        ),
        LoggedSet(
            workoutSessionId: sessionId,
            exerciseId: exerciseId,
            blockLabel: "D",
            exerciseOrder: 0,
            setNumber: 1,
            weightValue: 100.0,
            weightUnit: .kg,
            isPerHand: false,
            repsCompleted: 10,
            repsScope: .total,
            isCompleted: false
        )
    ]

    // 100 lb * 5 = 226.7962 kg; 2-DB 20 kg/hand * 2 * 5 = 200 kg; single-arm 20 kg * 5 each * 2 = 200 kg; incomplete ignored
    let volume = RunComparisonEngine.sessionVolumeKg(sets: sets)
    #expect(abs(volume - 626.7962) < 0.01)
}

@Test func computesVelocityDeltaAtComparableLoadWithPlainEnglishSummary() {
    let faster = RunComparisonEngine.velocityAtLoadDelta(
        current: [(weightKg: 43.09, meanVelocityMps: 1.11), (weightKg: 60.0, meanVelocityMps: 0.80)],
        previous: [(weightKg: 43.09, meanVelocityMps: 1.02)],
        targetLoadKg: 43.09,
        toleranceFraction: 0.05
    )
    #expect(faster != nil)
    #expect(abs((faster?.deltaMps ?? 0) - 0.09) < 0.001)
    #expect(faster?.summaryText.contains("+0.09 m/s") == true)
    #expect(faster?.summaryText.contains("faster") == true)

    let noMatch = RunComparisonEngine.velocityAtLoadDelta(
        current: [(weightKg: 80.0, meanVelocityMps: 0.65)],
        previous: [(weightKg: 40.0, meanVelocityMps: 1.05)],
        targetLoadKg: 40.0,
        toleranceFraction: 0.05
    )
    #expect(noMatch == nil)
}

@Test func handlesSlowerUnchangedAveragingAndInvalidVelocityInputs() {
    // Multi-sample averaging within ±5% of 100 kg (95...105 kg):
    // current avg = (0.88 + 0.92) / 2 = 0.90; previous avg = (1.02 + 0.98) / 2 = 1.00
    // delta = -0.10 m/s (-10.0%) slower
    let slower = RunComparisonEngine.velocityAtLoadDelta(
        current: [(weightKg: 96.0, meanVelocityMps: 0.88), (weightKg: 104.0, meanVelocityMps: 0.92), (weightKg: 120.0, meanVelocityMps: 0.60)],
        previous: [(weightKg: 98.0, meanVelocityMps: 1.02), (weightKg: 102.0, meanVelocityMps: 0.98)],
        targetLoadKg: 100.0,
        toleranceFraction: 0.05
    )
    #expect(slower != nil)
    #expect(abs((slower?.deltaMps ?? 0) - (-0.10)) < 0.001)
    #expect(abs((slower?.percentChange ?? 0) - (-10.0)) < 0.01)
    #expect(slower?.summaryText.contains("-0.10 m/s") == true)
    #expect(slower?.summaryText.contains("slower") == true)

    let unchanged = RunComparisonEngine.velocityAtLoadDelta(
        current: [(weightKg: 100.0, meanVelocityMps: 1.002)],
        previous: [(weightKg: 100.0, meanVelocityMps: 1.000)],
        targetLoadKg: 100.0,
        toleranceFraction: 0.05
    )
    #expect(unchanged?.summaryText == "0.00 m/s (0.0%) unchanged")

    // Invalid target load, negative tolerance, and non-positive velocity samples
    #expect(RunComparisonEngine.velocityAtLoadDelta(current: [(100, 1.0)], previous: [(100, 1.0)], targetLoadKg: 0.0) == nil)
    #expect(RunComparisonEngine.velocityAtLoadDelta(current: [(100, 1.0)], previous: [(100, 1.0)], targetLoadKg: 100.0, toleranceFraction: -0.05) == nil)
    #expect(RunComparisonEngine.velocityAtLoadDelta(current: [(100, 0.0)], previous: [(100, 1.0)], targetLoadKg: 100.0) == nil)
    #expect(RunComparisonEngine.velocityAtLoadDelta(current: [(0.0, 1.0)], previous: [(100, 1.0)], targetLoadKg: 100.0, toleranceFraction: 1.5) == nil)
}

@Test func computesLeftRightAsymmetryPercentageSafely() {
    let asym = RunComparisonEngine.asymmetryPercentage(leftMeanMps: 0.72, rightMeanMps: 0.80)
    #expect(abs(asym - 10.0) < 0.01)
    #expect(RunComparisonEngine.asymmetryPercentage(leftMeanMps: 0.0, rightMeanMps: 0.0) == 0.0)
    #expect(RunComparisonEngine.asymmetryPercentage(leftMeanMps: -0.5, rightMeanMps: 0.5) == 0.0)
}
