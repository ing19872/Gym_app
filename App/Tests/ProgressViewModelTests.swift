import Foundation
import Persistence
import Testing
import TrainingCore
@testable import GymApp

@MainActor
@Test func progressViewModelBuildsCycleSummaryAndNormalisesMixedUnitExerciseSeriesAcrossRuns() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let squat = try #require(try await container.exerciseRepository.findByName("Barbell Back Squat"))

    let cycle = CycleTemplate(ownerUserId: user.id, name: "Strength Block", weeksCount: 3, daysPerWeek: 3)
    let day1 = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 1, title: "Week 1 · Day 1")
    let blockA = BlockTemplate(sessionTemplateId: day1.id, label: "A", orderIndex: 0)
    let rx = ExercisePrescription(blockTemplateId: blockA.id, exerciseId: squat.id, orderIndex: 0)
    let set1 = SetPrescription(exercisePrescriptionId: rx.id, setNumber: 1, setRole: .topSetRM, targetReps: 2)
    let fullDay1 = FullSessionTemplate(
        session: day1,
        blocks: [BlockWithExercises(block: blockA, exercises: [ExercisePrescriptionBundle(prescription: rx, exercise: squat, sets: [set1])])]
    )
    try await container.programRepository.saveCycleTemplate(FullCycleTemplate(cycle: cycle, sessions: [fullDay1]))

    // Run #1 logged in lb: 225 lb x 2 (~102.06 kg)
    let run1 = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let d1r1 = try await container.workoutRepository.startWorkoutSession(
        from: day1.id,
        cycleRunId: run1.id,
        ownerUserId: user.id,
        performedAt: Date(timeIntervalSince1970: 1_700_000_000),
        defaultUnit: .lb
    )
    var s1 = try #require(d1r1.loggedSets.first)
    s1.weightValue = 225.0
    s1.weightUnit = .lb
    s1.repsCompleted = 2
    s1.isCompleted = true
    try await container.workoutRepository.saveLoggedSet(s1)
    try await container.workoutRepository.completeWorkoutSession(id: d1r1.session.id, completedAt: Date(timeIntervalSince1970: 1_700_003_600))

    // Run #2 logged in kg: 110 kg x 2 (~242.51 lb)
    let run2 = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let d1r2 = try await container.workoutRepository.startWorkoutSession(
        from: day1.id,
        cycleRunId: run2.id,
        ownerUserId: user.id,
        performedAt: Date(timeIntervalSince1970: 1_702_000_000),
        defaultUnit: .kg
    )
    var s2 = try #require(d1r2.loggedSets.first)
    s2.weightValue = 110.0
    s2.weightUnit = .kg
    s2.repsCompleted = 2
    s2.isCompleted = true
    try await container.workoutRepository.saveLoggedSet(s2)
    try await container.workoutRepository.completeWorkoutSession(id: d1r2.session.id, completedAt: Date(timeIntervalSince1970: 1_702_003_600))

    let vm = ProgressViewModel(
        workoutRepository: container.workoutRepository,
        programRepository: container.programRepository,
        exerciseRepository: container.exerciseRepository,
        displayUnit: .kg
    )

    await vm.loadOverview()
    #expect(vm.activeRunSummaries.count == 2)
    let run2Summary = try #require(vm.activeRunSummaries.first { $0.runNumber == 2 })
    #expect(run2Summary.completedSessions == 1)
    #expect(abs(run2Summary.totalVolumeKg - 220.0) < 0.1) // 110 kg * 2 reps

    let points = try await vm.loadExerciseProgress(exerciseId: squat.id)
    #expect(points.count == 2)
    #expect(points[0].runLabel == "Cycle 1")
    #expect(points[1].runLabel == "Cycle 2")

    // Both points normalised to displayUnit (.kg): Run #1 ~102.06 kg, Run #2 = 110.0 kg
    #expect(abs(points[0].topWeightDisplay - 102.058) < 0.1)
    #expect(abs(points[1].topWeightDisplay - 110.0) < 0.01)
    #expect(points[1].estimated1RMDisplay > points[0].estimated1RMDisplay)

    // Best 2RM across history should be 110 kg
    let prs = vm.computePersonalRecords(from: points)
    #expect(abs((prs.heaviestLoadDisplay ?? 0) - 110.0) < 0.01)
    #expect(abs((prs.best2RMDisplay ?? 0) - 110.0) < 0.01)
}

@MainActor
@Test func velocityAtLoadBandComparisonAndUnilateralAsymmetrySeries() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let squat = try #require(try await container.exerciseRepository.findByName("Barbell Back Squat"))
    let singleArmRow = try #require(try await container.exerciseRepository.findByName("DB Eccentric-Accentuated Single Arm Row"))

    let cycle = CycleTemplate(ownerUserId: user.id, name: "VBT Cycle", weeksCount: 3, daysPerWeek: 3)
    let day1 = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 1, title: "Day 1")
    let blockA = BlockTemplate(sessionTemplateId: day1.id, label: "A", orderIndex: 0)
    let squatRx = ExercisePrescription(blockTemplateId: blockA.id, exerciseId: squat.id, orderIndex: 0)
    let rowRx = ExercisePrescription(blockTemplateId: blockA.id, exerciseId: singleArmRow.id, orderIndex: 1)
    let fullDay = FullSessionTemplate(
        session: day1,
        blocks: [
            BlockWithExercises(
                block: blockA,
                exercises: [
                    ExercisePrescriptionBundle(prescription: squatRx, exercise: squat, sets: [SetPrescription(exercisePrescriptionId: squatRx.id, setNumber: 1, setRole: .working, targetReps: 3)]),
                    ExercisePrescriptionBundle(prescription: rowRx, exercise: singleArmRow, sets: [SetPrescription(exercisePrescriptionId: rowRx.id, setNumber: 1, setRole: .working, targetReps: 5)])
                ]
            )
        ]
    )
    try await container.programRepository.saveCycleTemplate(FullCycleTemplate(cycle: cycle, sessions: [fullDay]))

    // Cycle 1: 225 lb (~102.06 kg) @ 0.62 m/s, plus unilateral Left (0.72 m/s) & Right (0.80 m/s)
    let run1 = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let s1Detail = try await container.workoutRepository.startWorkoutSession(from: day1.id, cycleRunId: run1.id, ownerUserId: user.id, performedAt: Date(timeIntervalSince1970: 1_700_000_000), defaultUnit: .lb)
    var squatSet1 = try #require(s1Detail.loggedSets.first { $0.exerciseId == squat.id })
    squatSet1.weightValue = 225.0
    squatSet1.weightUnit = .lb
    squatSet1.repsCompleted = 3
    squatSet1.isCompleted = true
    try await container.workoutRepository.saveLoggedSet(squatSet1)
    try await container.vbtRecordingRepository.saveRecording(
        VBTSetRecording(loggedSetId: squatSet1.id, trackingMode: .barbellPlate, vbtProfile: .standardStrength, calibrationMethod: .plateDiameter, meanVelocityMps: 0.62, peakVelocityMps: 0.85, deviceModel: "iPhone 17"),
        reps: []
    )

    var rowSet1 = try #require(s1Detail.loggedSets.first { $0.exerciseId == singleArmRow.id })
    rowSet1.weightValue = 50.0
    rowSet1.weightUnit = .lb
    rowSet1.repsCompleted = 5
    rowSet1.isCompleted = true
    try await container.workoutRepository.saveLoggedSet(rowSet1)
    try await container.vbtRecordingRepository.saveRecording(
        VBTSetRecording(loggedSetId: rowSet1.id, limbSide: .left, trackingMode: .dumbbellPose, vbtProfile: .standardStrength, calibrationMethod: .lidarOneshot, meanVelocityMps: 0.72, deviceModel: "iPad Pro M2"),
        reps: []
    )
    try await container.vbtRecordingRepository.saveRecording(
        VBTSetRecording(loggedSetId: rowSet1.id, limbSide: .right, trackingMode: .dumbbellPose, vbtProfile: .standardStrength, calibrationMethod: .lidarOneshot, meanVelocityMps: 0.80, deviceModel: "iPad Pro M2"),
        reps: []
    )

    // Cycle 2: 102 kg @ 0.71 m/s (within ±5% of 102 kg) and 130 kg @ 0.41 m/s (outside band)
    let run2 = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let s2Detail = try await container.workoutRepository.startWorkoutSession(from: day1.id, cycleRunId: run2.id, ownerUserId: user.id, performedAt: Date(timeIntervalSince1970: 1_702_000_000), defaultUnit: .kg)
    var squatSet2 = try #require(s2Detail.loggedSets.first { $0.exerciseId == squat.id })
    squatSet2.weightValue = 102.0
    squatSet2.weightUnit = .kg
    squatSet2.repsCompleted = 3
    squatSet2.isCompleted = true
    try await container.workoutRepository.saveLoggedSet(squatSet2)
    try await container.vbtRecordingRepository.saveRecording(
        VBTSetRecording(loggedSetId: squatSet2.id, trackingMode: .barbellPlate, vbtProfile: .standardStrength, calibrationMethod: .plateDiameter, meanVelocityMps: 0.71, peakVelocityMps: 0.96, deviceModel: "iPhone 17"),
        reps: []
    )

    let heavySet = LoggedSet(workoutSessionId: s2Detail.session.id, exerciseId: squat.id, blockLabel: "A", exerciseOrder: 0, setNumber: 2, weightValue: 130.0, weightUnit: .kg, repsCompleted: 1, isCompleted: true)
    try await container.workoutRepository.saveLoggedSet(heavySet)
    try await container.vbtRecordingRepository.saveRecording(
        VBTSetRecording(loggedSetId: heavySet.id, trackingMode: .barbellPlate, vbtProfile: .standardStrength, calibrationMethod: .plateDiameter, meanVelocityMps: 0.41, peakVelocityMps: 0.58, deviceModel: "iPhone 17"),
        reps: []
    )

    let vm = ProgressViewModel(
        workoutRepository: container.workoutRepository,
        programRepository: container.programRepository,
        exerciseRepository: container.exerciseRepository,
        vbtRecordingRepository: container.vbtRecordingRepository,
        displayUnit: .kg
    )

    let bandPoints = try await vm.loadVelocityAtLoad(exerciseId: squat.id, targetLoadDisplay: 102.0, tolerancePct: 5.0)
    #expect(bandPoints.count == 2)
    #expect(bandPoints[0].runLabel == "Cycle 1")
    #expect(abs(bandPoints[0].meanVelocityMps - 0.62) < 0.001)
    #expect(bandPoints[1].runLabel == "Cycle 2")
    #expect(abs(bandPoints[1].meanVelocityMps - 0.71) < 0.001)

    let asymmetry = try await vm.loadUnilateralAsymmetry(exerciseId: singleArmRow.id)
    #expect(asymmetry.count == 1)
    #expect(abs((asymmetry.first?.leftVelocityMps ?? 0) - 0.72) < 0.001)
    #expect(abs((asymmetry.first?.rightVelocityMps ?? 0) - 0.80) < 0.001)
    #expect(abs((asymmetry.first?.asymmetryPct ?? 0) - 10.0) < 0.1)
}
