import Foundation
import Persistence
import Testing
import TrainingCore
@testable import GymApp

@MainActor
@Test func activeWorkoutBindsPreviousRunAutoFillsBackoffPersistsAndSkipsWithReason() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let clean = try #require(try await container.exerciseRepository.findByName("Hang Power Clean"))
    let dropJump = try #require(try await container.exerciseRepository.findByName("2-DB Drop Box Jump"))

    // Build a 1-week cycle with Day 2: Hang Power Clean (Set 1 = Top 2RM, Set 2 = 90% back-off) + Drop Box Jump.
    let cycle = CycleTemplate(ownerUserId: user.id, name: "Strength Block", weeksCount: 3, daysPerWeek: 3)
    let day2 = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 2, title: "Week 1 · Day 2")
    let blockE = BlockTemplate(sessionTemplateId: day2.id, label: "E", orderIndex: 0, blockType: .superset)
    let cleanRx = ExercisePrescription(blockTemplateId: blockE.id, exerciseId: clean.id, orderIndex: 0, cues: "Explosive pull", restSeconds: 120)
    let jumpRx = ExercisePrescription(blockTemplateId: blockE.id, exerciseId: dropJump.id, orderIndex: 1, cues: "10-20 lb each")

    let cleanSet1 = SetPrescription(exercisePrescriptionId: cleanRx.id, setNumber: 1, setRole: .topSetRM, targetReps: 2)
    let cleanSet2 = SetPrescription(exercisePrescriptionId: cleanRx.id, setNumber: 2, setRole: .backoff, targetReps: 2, loadPrescriptionType: .percentTopSet, loadPercentage: 90.0)
    let jumpSet1 = SetPrescription(exercisePrescriptionId: jumpRx.id, setNumber: 1, setRole: .working, targetReps: 1)

    let fullDay2 = FullSessionTemplate(
        session: day2,
        blocks: [
            BlockWithExercises(
                block: blockE,
                exercises: [
                    ExercisePrescriptionBundle(prescription: cleanRx, exercise: clean, sets: [cleanSet1, cleanSet2]),
                    ExercisePrescriptionBundle(prescription: jumpRx, exercise: dropJump, sets: [jumpSet1])
                ]
            )
        ]
    )
    try await container.programRepository.saveCycleTemplate(FullCycleTemplate(cycle: cycle, sessions: [fullDay2]))

    // Log Run #1 Day 2: Hang Power Clean Set 1 = 205 lb x 2, Drop Box Jump = 24 in @ 15 lb x 1.
    let run1 = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let vm1 = ActiveWorkoutViewModel(
        workoutRepository: container.workoutRepository,
        exerciseRepository: container.exerciseRepository,
        vbtRecordingRepository: container.vbtRecordingRepository
    )
    try await vm1.startSession(from: fullDay2, cycleRun: run1, ownerUserId: user.id, defaultUnit: .lb)

    var r1CleanSet1 = try #require(vm1.loggedSets.first { $0.exerciseId == clean.id && $0.setNumber == 1 })
    r1CleanSet1.weightValue = 205.0
    r1CleanSet1.repsCompleted = 2
    try await vm1.updateSet(r1CleanSet1)
    try await vm1.toggleSetCompleted(setId: r1CleanSet1.id)

    var r1JumpSet1 = try #require(vm1.loggedSets.first { $0.exerciseId == dropJump.id && $0.setNumber == 1 })
    r1JumpSet1.weightValue = 15.0
    r1JumpSet1.repsCompleted = 1
    r1JumpSet1.heightValue = 24.0
    r1JumpSet1.heightUnit = .inches
    try await vm1.updateSet(r1JumpSet1)
    try await vm1.toggleSetCompleted(setId: r1JumpSet1.id)
    try await vm1.finishWorkout()

    // Start Run #2 Day 2!
    let run2 = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let vm2 = ActiveWorkoutViewModel(
        workoutRepository: container.workoutRepository,
        exerciseRepository: container.exerciseRepository,
        vbtRecordingRepository: container.vbtRecordingRepository
    )
    try await vm2.startSession(from: fullDay2, cycleRun: run2, ownerUserId: user.id, defaultUnit: .lb)

    // 1. Previous-run reference binds Run #1's 205 lb x 2 cleanly.
    let r2CleanSet1 = try #require(vm2.loggedSets.first { $0.exerciseId == clean.id && $0.setNumber == 1 })
    let prevText = vm2.previousReferenceText(for: r2CleanSet1)
    #expect(prevText?.contains("205") == true)
    #expect(prevText?.contains("Optional(") == false)

    // 2. Logging Run #2 Set 1 (Top 2RM = 225 lb) auto-fills Set 2 (90% back-off) with 202.5 lb!
    var updatedTop = r2CleanSet1
    updatedTop.weightValue = 225.0
    updatedTop.repsCompleted = 2
    try await vm2.updateSet(updatedTop)
    try await vm2.toggleSetCompleted(setId: updatedTop.id)

    let r2CleanSet2 = try #require(vm2.loggedSets.first { $0.exerciseId == clean.id && $0.setNumber == 2 })
    #expect(r2CleanSet2.weightValue == 202.5)

    // 3. Skip Drop Box Jump with reason "Knee pain" -> marks uncompleted set with notes & persists.
    try await vm2.skipExercise(blockLabel: "E", exerciseId: dropJump.id, reason: "Knee pain")
    let skippedJump = try #require(vm2.loggedSets.first { $0.exerciseId == dropJump.id })
    #expect(!skippedJump.isCompleted)
    #expect(skippedJump.notes == "Skipped: Knee pain")
    #expect(vm2.skippedReason(blockLabel: "E", exerciseId: dropJump.id) == "Knee pain")

    // 4. Verify immediate SQLite persistence (no unsaved buffer loss).
    let cleanHistory = try await container.workoutRepository.fetchExerciseHistory(exerciseId: clean.id)
    #expect(cleanHistory.count == 2)
    #expect(cleanHistory.last?.sets.first?.weightValue == 225.0)
    #expect(cleanHistory.last?.sets.first?.isCompleted == true)

    // 5. Verify atomic ID-scoped updateSet preserves prior field edits and addExercise avoids block label collisions.
    await vm2.updateSet(id: updatedTop.id) { $0.rpeActual = 8.5 }
    let afterRPE = try #require(vm2.loggedSets.first { $0.id == updatedTop.id })
    #expect(afterRPE.weightValue == 225.0)
    #expect(afterRPE.isCompleted == true)
    #expect(afterRPE.rpeActual == 8.5)

    let squat = try #require(try await container.exerciseRepository.findByName("Barbell Back Squat"))
    try await vm2.addExercise(squat, defaultUnit: .lb)
    let addedBlock = try #require(vm2.loggedSets.first { $0.exerciseId == squat.id }?.blockLabel)
    #expect(addedBlock != "E")
}

@MainActor
@Test func fillRemainingSetsWithFirstSetWeightCopiesWeightAndUnitAcrossSets() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let squat = try #require(try await container.exerciseRepository.findByName("Barbell Back Squat"))
    let row = try #require(try await container.exerciseRepository.findByName("Machine Chest-Supported Row"))

    let cycle = CycleTemplate(ownerUserId: user.id, name: "Fill Test", weeksCount: 1, daysPerWeek: 1)
    let day = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 1, title: "Day 1")
    let blockA = BlockTemplate(sessionTemplateId: day.id, label: "A", orderIndex: 0, blockType: .superset)
    let squatRx = ExercisePrescription(blockTemplateId: blockA.id, exerciseId: squat.id, orderIndex: 0)
    let rowRx = ExercisePrescription(blockTemplateId: blockA.id, exerciseId: row.id, orderIndex: 1)
    let squatSets = (1...3).map { SetPrescription(exercisePrescriptionId: squatRx.id, setNumber: $0, setRole: .working, targetReps: 5) }
    let rowSets = [SetPrescription(exercisePrescriptionId: rowRx.id, setNumber: 1, setRole: .working, targetReps: 10)]
    let fullDay = FullSessionTemplate(
        session: day,
        blocks: [
            BlockWithExercises(
                block: blockA,
                exercises: [
                    ExercisePrescriptionBundle(prescription: squatRx, exercise: squat, sets: squatSets),
                    ExercisePrescriptionBundle(prescription: rowRx, exercise: row, sets: rowSets)
                ]
            )
        ]
    )
    try await container.programRepository.saveCycleTemplate(FullCycleTemplate(cycle: cycle, sessions: [fullDay]))

    let vm = ActiveWorkoutViewModel(
        workoutRepository: container.workoutRepository,
        exerciseRepository: container.exerciseRepository,
        vbtRecordingRepository: container.vbtRecordingRepository
    )
    try await vm.startSession(from: fullDay, cycleRun: nil, ownerUserId: user.id, defaultUnit: .lb)

    let squatSet1 = try #require(vm.loggedSets.first { $0.exerciseId == squat.id && $0.setNumber == 1 })
    await vm.updateSet(id: squatSet1.id) {
        $0.weightValue = 100.0
        $0.weightUnit = .kg
    }

    try await vm.fillRemainingSetsWithFirstSetWeight(blockLabel: "A", exerciseId: squat.id)

    let updatedSquatSets = vm.loggedSets
        .filter { $0.exerciseId == squat.id }
        .sorted { $0.setNumber < $1.setNumber }
    #expect(updatedSquatSets.count == 3)
    #expect(updatedSquatSets.allSatisfy { $0.weightValue == 100.0 && $0.weightUnit == .kg })

    // Other exercise in the same block remains untouched.
    let rowSet1 = try #require(vm.loggedSets.first { $0.exerciseId == row.id })
    #expect(rowSet1.weightValue == nil)
}

@MainActor
@Test func previousReferenceTextConvertsBetweenUnitsWithoutDrift() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let squat = try #require(try await container.exerciseRepository.findByName("Barbell Back Squat"))

    let cycle = CycleTemplate(ownerUserId: user.id, name: "Unit Toggle Cycle", weeksCount: 1, daysPerWeek: 1)
    let day = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 1, title: "Day 1")
    let blockA = BlockTemplate(sessionTemplateId: day.id, label: "A", orderIndex: 0, blockType: .straight)
    let squatRx = ExercisePrescription(blockTemplateId: blockA.id, exerciseId: squat.id, orderIndex: 0)
    let squatSet = SetPrescription(exercisePrescriptionId: squatRx.id, setNumber: 1, setRole: .working, targetReps: 5)
    let fullDay = FullSessionTemplate(
        session: day,
        blocks: [
            BlockWithExercises(
                block: blockA,
                exercises: [ExercisePrescriptionBundle(prescription: squatRx, exercise: squat, sets: [squatSet])]
            )
        ]
    )
    try await container.programRepository.saveCycleTemplate(FullCycleTemplate(cycle: cycle, sessions: [fullDay]))

    let run1 = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let vm1 = ActiveWorkoutViewModel(
        workoutRepository: container.workoutRepository,
        exerciseRepository: container.exerciseRepository,
        vbtRecordingRepository: container.vbtRecordingRepository
    )
    try await vm1.startSession(from: fullDay, cycleRun: run1, ownerUserId: user.id, defaultUnit: .kg)
    let s1 = try #require(vm1.loggedSets.first)
    await vm1.updateSet(id: s1.id) {
        $0.weightValue = 100.0
        $0.weightUnit = .kg
        $0.repsCompleted = 5
    }
    try await vm1.toggleSetCompleted(setId: s1.id)
    try await vm1.finishWorkout()

    let run2 = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let vm2 = ActiveWorkoutViewModel(
        workoutRepository: container.workoutRepository,
        exerciseRepository: container.exerciseRepository,
        vbtRecordingRepository: container.vbtRecordingRepository
    )
    try await vm2.startSession(from: fullDay, cycleRun: run2, ownerUserId: user.id, defaultUnit: .kg)
    let s2 = try #require(vm2.loggedSets.first)

    let inKg = vm2.previousReferenceText(for: s2, displayUnit: .kg)
    let inLb = vm2.previousReferenceText(for: s2, displayUnit: .lb)
    let backToKg = vm2.previousReferenceText(for: s2, displayUnit: .kg)

    #expect(inKg?.contains("100 kg") == true)
    #expect(inLb?.contains("220.5 lb") == true)
    #expect(backToKg == inKg)
}

@MainActor
@Test func perExerciseUnitToggleIsolatesExercisesInSameBlockWithoutDrift() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let squat = try #require(try await container.exerciseRepository.findByName("Barbell Back Squat"))
    let row = try #require(try await container.exerciseRepository.findByName("Machine Chest-Supported Row"))

    let cycle = CycleTemplate(ownerUserId: user.id, name: "Per-Exercise Unit Test", weeksCount: 1, daysPerWeek: 1)
    let day = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 1, title: "Day 1")
    let blockA = BlockTemplate(sessionTemplateId: day.id, label: "A", orderIndex: 0, blockType: .superset)
    let squatRx = ExercisePrescription(blockTemplateId: blockA.id, exerciseId: squat.id, orderIndex: 0)
    let rowRx = ExercisePrescription(blockTemplateId: blockA.id, exerciseId: row.id, orderIndex: 1)
    let squatSetRx = SetPrescription(exercisePrescriptionId: squatRx.id, setNumber: 1, setRole: .working, targetReps: 5)
    let rowSetRx = SetPrescription(exercisePrescriptionId: rowRx.id, setNumber: 1, setRole: .working, targetReps: 10)
    let fullDay = FullSessionTemplate(
        session: day,
        blocks: [
            BlockWithExercises(
                block: blockA,
                exercises: [
                    ExercisePrescriptionBundle(prescription: squatRx, exercise: squat, sets: [squatSetRx]),
                    ExercisePrescriptionBundle(prescription: rowRx, exercise: row, sets: [rowSetRx])
                ]
            )
        ]
    )
    try await container.programRepository.saveCycleTemplate(FullCycleTemplate(cycle: cycle, sessions: [fullDay]))

    let vm = ActiveWorkoutViewModel(
        workoutRepository: container.workoutRepository,
        exerciseRepository: container.exerciseRepository,
        vbtRecordingRepository: container.vbtRecordingRepository
    )
    try await vm.startSession(from: fullDay, cycleRun: nil, ownerUserId: user.id, defaultUnit: .lb)

    let squatSlot = ExerciseSlotKey(blockLabel: "A", exerciseId: squat.id)
    let rowSlot = ExerciseSlotKey(blockLabel: "A", exerciseId: row.id)

    let squatSet = try #require(vm.loggedSets.first { $0.exerciseId == squat.id })
    let rowSet = try #require(vm.loggedSets.first { $0.exerciseId == row.id })

    await vm.updateSet(id: squatSet.id) {
        $0.weightValue = 100.0
        $0.weightUnit = .kg
    }
    await vm.updateSet(id: rowSet.id) {
        $0.weightValue = 135.0
        $0.weightUnit = .lb
    }

    let latestSquat = try #require(vm.loggedSets.first { $0.id == squatSet.id })
    let latestRow = try #require(vm.loggedSets.first { $0.id == rowSet.id })

    vm.setDisplayUnit(.kg, for: squatSlot)
    #expect(vm.displayUnit(for: squatSlot, defaultUnit: .lb) == .kg)
    #expect(vm.displayUnit(for: rowSlot, defaultUnit: .lb) == .lb)

    // Repeatedly toggle Squat between kg and lb: zero rounding drift and Row stays unaffected.
    for _ in 0..<25 {
        vm.setDisplayUnit(.lb, for: squatSlot)
        let lbVal = try #require(vm.displayWeight(for: latestSquat, displayUnit: .lb))
        #expect(abs(lbVal - 220.46226218) < 0.001)
        #expect(vm.displayUnit(for: rowSlot, defaultUnit: .lb) == .lb)
        #expect(vm.displayWeight(for: latestRow, displayUnit: .lb) == 135.0)

        vm.setDisplayUnit(.kg, for: squatSlot)
        let kgVal = try #require(vm.displayWeight(for: latestSquat, displayUnit: .kg))
        #expect(kgVal == 100.0)
    }

    // Stored canonical set values remain untouched.
    let persistedSquat = try #require(vm.loggedSets.first { $0.id == squatSet.id })
    #expect(persistedSquat.weightValue == 100.0)
    #expect(persistedSquat.weightUnit == .kg)
}
