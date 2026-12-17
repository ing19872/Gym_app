import Foundation
import Testing
@testable import TrainingCore

@Test func calculatesTopSetBackoffWithRoundingAndHandlesInvalidInputs() {
    let prescriptionId = UUID()
    let backoff90 = SetPrescription(
        exercisePrescriptionId: prescriptionId,
        setNumber: 5,
        setRole: .backoff,
        targetReps: 2,
        loadPrescriptionType: .percentTopSet,
        loadPercentage: 90.0
    )

    #expect(
        BackoffCalculator.suggestedWeight(
            for: backoff90,
            topSetWeight: 135.0,
            topSetUnit: .lb,
            estimated1RMKg: nil,
            targetUnit: .lb
        ) == 122.5
    )
    #expect(
        BackoffCalculator.suggestedWeight(
            for: backoff90,
            topSetWeight: 225.0,
            topSetUnit: .lb,
            estimated1RMKg: nil,
            targetUnit: .lb
        ) == 202.5
    )
    #expect(
        BackoffCalculator.suggestedWeight(
            for: backoff90,
            topSetWeight: nil,
            topSetUnit: .lb,
            estimated1RMKg: nil,
            targetUnit: .lb
        ) == nil
    )
    #expect(
        BackoffCalculator.suggestedWeight(
            for: backoff90,
            topSetWeight: 0.0,
            topSetUnit: .lb,
            estimated1RMKg: nil,
            targetUnit: .lb
        ) == nil
    )
    #expect(
        BackoffCalculator.suggestedWeight(
            for: backoff90,
            topSetWeight: .nan,
            topSetUnit: .lb,
            estimated1RMKg: nil,
            targetUnit: .lb
        ) == nil
    )

    let backoff875 = SetPrescription(
        exercisePrescriptionId: prescriptionId,
        setNumber: 6,
        setRole: .backoff,
        targetReps: 3,
        loadPrescriptionType: .percentTopSet,
        loadPercentage: 87.5
    )
    #expect(
        BackoffCalculator.suggestedWeight(
            for: backoff875,
            topSetWeight: 100.0,
            topSetUnit: .kg,
            estimated1RMKg: nil,
            targetUnit: .kg
        ) == 87.5
    )
}

@Test func calculatesPercent1RMAndReturnsNilForManualPrescription() {
    let prescriptionId = UUID()
    let percent1RMSet = SetPrescription(
        exercisePrescriptionId: prescriptionId,
        setNumber: 1,
        setRole: .working,
        targetReps: 5,
        loadPrescriptionType: .percent1RM,
        loadPercentage: 80.0
    )
    #expect(
        BackoffCalculator.suggestedWeight(
            for: percent1RMSet,
            topSetWeight: nil,
            topSetUnit: .kg,
            estimated1RMKg: 100.0,
            targetUnit: .kg
        ) == 80.0
    )
    #expect(
        BackoffCalculator.suggestedWeight(
            for: percent1RMSet,
            topSetWeight: nil,
            topSetUnit: .kg,
            estimated1RMKg: nil,
            targetUnit: .kg
        ) == nil
    )

    let manualSet = SetPrescription(
        exercisePrescriptionId: prescriptionId,
        setNumber: 2,
        setRole: .working,
        loadPrescriptionType: .manual,
        loadPercentage: 80.0
    )
    #expect(
        BackoffCalculator.suggestedWeight(
            for: manualSet,
            topSetWeight: 200.0,
            topSetUnit: .lb,
            estimated1RMKg: 120.0,
            targetUnit: .lb
        ) == nil
    )
}

@Test func convertsAcrossUnitsAndRejectsInvalidLoadPercentages() {
    let prescriptionId = UUID()
    let backoff90 = SetPrescription(
        exercisePrescriptionId: prescriptionId,
        setNumber: 1,
        setRole: .backoff,
        loadPrescriptionType: .percentTopSet,
        loadPercentage: 90.0
    )

    // 100 kg top set -> lb (~220.462 lb) * 90% = 198.416 lb -> rounds to 197.5 lb
    #expect(
        BackoffCalculator.suggestedWeight(
            for: backoff90,
            topSetWeight: 100.0,
            topSetUnit: .kg,
            estimated1RMKg: nil,
            targetUnit: .lb
        ) == 197.5
    )

    // 225 lb top set -> kg (~102.058 kg) * 90% = 91.852 kg -> rounds to 91.25 kg (nearest 1.25)
    #expect(
        BackoffCalculator.suggestedWeight(
            for: backoff90,
            topSetWeight: 225.0,
            topSetUnit: .lb,
            estimated1RMKg: nil,
            targetUnit: .kg
        ) == 91.25
    )

    // 100 kg e1RM -> lb (~220.462 lb) * 80% = 176.37 lb -> rounds to 177.5 lb
    let percent1RM80 = SetPrescription(
        exercisePrescriptionId: prescriptionId,
        setNumber: 2,
        setRole: .working,
        loadPrescriptionType: .percent1RM,
        loadPercentage: 80.0
    )
    #expect(
        BackoffCalculator.suggestedWeight(
            for: percent1RM80,
            topSetWeight: nil,
            topSetUnit: .lb,
            estimated1RMKg: 100.0,
            targetUnit: .lb
        ) == 177.5
    )

    for invalidPct in [nil, 0.0, -10.0, Double.nan, Double.infinity] {
        let invalidSet = SetPrescription(
            exercisePrescriptionId: prescriptionId,
            setNumber: 3,
            setRole: .backoff,
            loadPrescriptionType: .percentTopSet,
            loadPercentage: invalidPct
        )
        #expect(
            BackoffCalculator.suggestedWeight(
                for: invalidSet,
                topSetWeight: 200.0,
                topSetUnit: .lb,
                estimated1RMKg: 120.0,
                targetUnit: .lb
            ) == nil
        )
    }
}
