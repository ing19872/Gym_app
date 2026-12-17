import Foundation
import Testing
import TrainingCore
@testable import Persistence

@Test func editingTemplateNeverMutatesCompletedRunHistory() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let programRepo = SQLiteProgramRepository(database: appDB)
    let workoutRepo = SQLiteWorkoutRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()
    let squat = Exercise(
        name: "Back Squat",
        category: .strength,
        equipmentType: .barbell,
        movementPattern: .squat,
        defaultVbtMode: .barbellPlate,
        vbtProfile: .standardStrength
    )
    try await exerciseRepo.save(squat)

    let cycle = CycleTemplate(ownerUserId: user.id, name: "GPP", weeksCount: 3, daysPerWeek: 3)
    let day1 = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 1, title: "Day 1")
    let blockA = BlockTemplate(sessionTemplateId: day1.id, label: "A", orderIndex: 0, blockType: .straight)
    let rx = ExercisePrescription(blockTemplateId: blockA.id, exerciseId: squat.id, orderIndex: 0)
    let set1 = SetPrescription(exercisePrescriptionId: rx.id, setNumber: 1, setRole: .working, targetReps: 5)

    try await programRepo.saveCycleTemplate(
        FullCycleTemplate(
            cycle: cycle,
            sessions: [
                FullSessionTemplate(
                    session: day1,
                    blocks: [BlockWithExercises(block: blockA, exercises: [ExercisePrescriptionBundle(prescription: rx, exercise: squat, sets: [set1])])]
                )
            ]
        )
    )

    // Run #1: log Set 1 = 185 lb x 5 and complete the session.
    let run1 = try await workoutRepo.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    #expect(run1.runNumber == 1)

    let detail1 = try await workoutRepo.startWorkoutSession(
        from: day1.id,
        cycleRunId: run1.id,
        ownerUserId: user.id,
        performedAt: Date(timeIntervalSince1970: 1_700_000_000),
        defaultUnit: .lb
    )
    var logged = try #require(detail1.loggedSets.first)
    logged.weightValue = 185.0
    logged.repsCompleted = 5
    logged.isCompleted = true
    logged.completedAt = Date(timeIntervalSince1970: 1_700_000_100)
    try await workoutRepo.saveLoggedSet(logged)
    try await workoutRepo.completeWorkoutSession(id: detail1.session.id, completedAt: Date(timeIntervalSince1970: 1_700_003_600))

    // Edit template: change Day 1 to 2 sets x 8 reps.
    let updatedSet1 = SetPrescription(exercisePrescriptionId: rx.id, setNumber: 1, setRole: .working, targetReps: 8)
    let updatedSet2 = SetPrescription(exercisePrescriptionId: rx.id, setNumber: 2, setRole: .working, targetReps: 8)
    try await programRepo.saveCycleTemplate(
        FullCycleTemplate(
            cycle: cycle,
            sessions: [
                FullSessionTemplate(
                    session: day1,
                    blocks: [BlockWithExercises(block: blockA, exercises: [ExercisePrescriptionBundle(prescription: rx, exercise: squat, sets: [updatedSet1, updatedSet2])])]
                )
            ]
        )
    )

    // Historical Run #1 logged set must be untouched.
    let history = try await workoutRepo.fetchExerciseHistory(exerciseId: squat.id)
    #expect(history.count == 1)
    #expect(history.first?.sets.count == 1)
    #expect(history.first?.sets.first?.weightValue == 185.0)
    #expect(history.first?.sets.first?.repsCompleted == 5)

    // Starting Run #2 picks up the updated 2-set template.
    let run2 = try await workoutRepo.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    #expect(run2.runNumber == 2)
    let detail2 = try await workoutRepo.startWorkoutSession(
        from: day1.id,
        cycleRunId: run2.id,
        ownerUserId: user.id,
        performedAt: Date(timeIntervalSince1970: 1_702_000_000),
        defaultUnit: .lb
    )
    #expect(detail2.loggedSets.count == 2)
}

@Test func startingRunTwoWhileRunOneActiveIncrementsMonotonicallyAndMatchesAcrossDates() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let programRepo = SQLiteProgramRepository(database: appDB)
    let workoutRepo = SQLiteWorkoutRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()
    let clean = Exercise(
        name: "Hang Power Clean",
        category: .power,
        equipmentType: .barbell,
        movementPattern: .olympic,
        defaultVbtMode: .barbellPlate,
        vbtProfile: .olympicPull
    )
    try await exerciseRepo.save(clean)

    let cycle = CycleTemplate(ownerUserId: user.id, name: "GPP", weeksCount: 3, daysPerWeek: 3)
    let day2 = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 2, title: "Day 2")
    let blockE = BlockTemplate(sessionTemplateId: day2.id, label: "E", orderIndex: 0, blockType: .superset)
    let rx = ExercisePrescription(blockTemplateId: blockE.id, exerciseId: clean.id, orderIndex: 0)
    let set1 = SetPrescription(exercisePrescriptionId: rx.id, setNumber: 1, setRole: .build, targetReps: 3)

    try await programRepo.saveCycleTemplate(
        FullCycleTemplate(
            cycle: cycle,
            sessions: [
                FullSessionTemplate(
                    session: day2,
                    blocks: [BlockWithExercises(block: blockE, exercises: [ExercisePrescriptionBundle(prescription: rx, exercise: clean, sets: [set1])])]
                )
            ]
        )
    )

    // Run #1 remains .active while Day 2 is logged on Thursday.
    let run1 = try await workoutRepo.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let thursday = Date(timeIntervalSince1970: 1_700_092_800)
    let session1 = try await workoutRepo.startWorkoutSession(
        from: day2.id,
        cycleRunId: run1.id,
        ownerUserId: user.id,
        performedAt: thursday,
        defaultUnit: .lb
    )
    var s1Set = try #require(session1.loggedSets.first)
    s1Set.weightValue = 135.0
    s1Set.repsCompleted = 3
    s1Set.isCompleted = true
    try await workoutRepo.saveLoggedSet(s1Set)
    try await workoutRepo.completeWorkoutSession(id: session1.session.id, completedAt: thursday.addingTimeInterval(3600))

    // Start Run #2 while Run #1 is still active.
    let run2 = try await workoutRepo.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    #expect(run2.runNumber == 2)
    let activeRuns = try await workoutRepo.fetchActiveCycleRuns()
    #expect(activeRuns.count == 2)

    // Query previousRunSets for Run #2 Day 2 regardless of weekday.
    let prevSets = try await workoutRepo.previousRunSets(
        cycleTemplateId: cycle.id,
        weekNumber: 1,
        dayNumber: 2,
        exerciseId: clean.id,
        beforeRunNumber: 2
    )
    #expect(prevSets.count == 1)
    #expect(prevSets.first?.weightValue == 135.0)
}

@Test func togglingRepExcludedRecomputesRecordingVelocityLossAndMean() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let workoutRepo = SQLiteWorkoutRepository(database: appDB)
    let vbtRepo = SQLiteVBTRecordingRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()
    let squat = Exercise(name: "Back Squat", category: .strength, equipmentType: .barbell, movementPattern: .squat)
    try await exerciseRepo.save(squat)

    let freestyle = try await workoutRepo.startWorkoutSession(
        from: nil,
        cycleRunId: nil,
        ownerUserId: user.id,
        performedAt: Date(timeIntervalSince1970: 1_700_000_000),
        defaultUnit: .kg
    )
    let set = LoggedSet(
        workoutSessionId: freestyle.session.id,
        exerciseId: squat.id,
        blockLabel: "A",
        exerciseOrder: 0,
        setNumber: 1,
        weightValue: 100.0,
        weightUnit: .kg,
        repsCompleted: 2,
        isCompleted: true
    )
    try await workoutRepo.saveLoggedSet(set)

    let recording = VBTSetRecording(
        loggedSetId: set.id,
        limbSide: .bilateral,
        trackingMode: .barbellPlate,
        vbtProfile: .standardStrength,
        calibrationMethod: .plateDiameter,
        calibrationValueMm: 450.0,
        fps: 60,
        videoLocalPath: "clips/squat.mov",
        rawTrajectoryPath: "clips/squat.json",
        meanVelocityMps: 0.703,
        peakVelocityMps: 0.90,
        velocityLossPct: 55.6,
        meanRomCm: 62.0,
        deviceModel: "iPhone 11"
    )
    let rep1Unrack = VBTRep(
        vbtSetRecordingId: recording.id,
        repNumber: 1,
        startTimestampSec: 0.2,
        peakTimestampSec: 0.5,
        endTimestampSec: 0.8,
        meanVelocityMps: 0.40,
        peakVelocityMps: 0.55,
        romCm: 18.0,
        concentricDurationMs: 600,
        eccentricDurationMs: 0
    )
    let rep2 = VBTRep(
        vbtSetRecordingId: recording.id,
        repNumber: 2,
        startTimestampSec: 2.0,
        peakTimestampSec: 2.4,
        endTimestampSec: 2.7,
        meanVelocityMps: 0.90,
        peakVelocityMps: 1.25,
        romCm: 65.0,
        concentricDurationMs: 700,
        eccentricDurationMs: 1100
    )
    let rep3 = VBTRep(
        vbtSetRecordingId: recording.id,
        repNumber: 3,
        startTimestampSec: 4.0,
        peakTimestampSec: 4.5,
        endTimestampSec: 4.9,
        meanVelocityMps: 0.81,
        peakVelocityMps: 1.15,
        romCm: 63.0,
        concentricDurationMs: 900,
        eccentricDurationMs: 1200
    )

    try await vbtRepo.saveRecording(recording, reps: [rep1Unrack, rep2, rep3])

    // Exclude Rep #1 (unrack) -> remaining reps: 0.90 m/s and 0.81 m/s.
    let updated = try await vbtRepo.toggleRepExcluded(repId: rep1Unrack.id, isExcluded: true)
    #expect(abs((updated.meanVelocityMps ?? 0) - 0.855) < 0.001)
    #expect(abs((updated.peakVelocityMps ?? 0) - 1.25) < 0.001)
    #expect(abs((updated.velocityLossPct ?? 0) - 10.0) < 0.01)
    #expect(abs((updated.meanRomCm ?? 0) - 64.0) < 0.01)

    // Verify keepVideoForever & pruning query.
    let unstarredBefore = try await vbtRepo.fetchUnstarredRecordingsWithVideoOrderedOldestFirst()
    #expect(unstarredBefore.count == 1)
    try await vbtRepo.setKeepVideoForever(recordingId: recording.id, keep: true)
    let unstarredAfter = try await vbtRepo.fetchUnstarredRecordingsWithVideoOrderedOldestFirst()
    #expect(unstarredAfter.isEmpty)
}

@Test func previousRunSetsIgnoresSkippedOrUncompletedSessions() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let programRepo = SQLiteProgramRepository(database: appDB)
    let workoutRepo = SQLiteWorkoutRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()
    let squat = Exercise(name: "Goblet Squat", category: .strength, equipmentType: .dumbbellSingle, movementPattern: .squat)
    try await exerciseRepo.save(squat)

    let cycle = CycleTemplate(ownerUserId: user.id, name: "GPP", weeksCount: 3, daysPerWeek: 3)
    let day1 = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 1, title: "Day 1")
    let blockD = BlockTemplate(sessionTemplateId: day1.id, label: "D", orderIndex: 0)
    let rx = ExercisePrescription(blockTemplateId: blockD.id, exerciseId: squat.id, orderIndex: 0)
    let set1 = SetPrescription(exercisePrescriptionId: rx.id, setNumber: 1, targetReps: 8)
    try await programRepo.saveCycleTemplate(
        FullCycleTemplate(
            cycle: cycle,
            sessions: [
                FullSessionTemplate(
                    session: day1,
                    blocks: [BlockWithExercises(block: blockD, exercises: [ExercisePrescriptionBundle(prescription: rx, exercise: squat, sets: [set1])])]
                )
            ]
        )
    )

    // Run #1: completed at 50 lb x 8.
    let run1 = try await workoutRepo.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let detail1 = try await workoutRepo.startWorkoutSession(from: day1.id, cycleRunId: run1.id, ownerUserId: user.id, performedAt: Date(timeIntervalSince1970: 1_700_000_000), defaultUnit: .lb)
    var setRun1 = try #require(detail1.loggedSets.first)
    setRun1.weightValue = 50.0
    setRun1.repsCompleted = 8
    setRun1.isCompleted = true
    try await workoutRepo.saveLoggedSet(setRun1)
    try await workoutRepo.completeWorkoutSession(id: detail1.session.id, completedAt: Date(timeIntervalSince1970: 1_700_003_600))

    // Run #2: skipped ("Knee pain" -> isCompleted stays false, weightValue stays nil).
    let run2 = try await workoutRepo.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
    let detail2 = try await workoutRepo.startWorkoutSession(from: day1.id, cycleRunId: run2.id, ownerUserId: user.id, performedAt: Date(timeIntervalSince1970: 1_701_000_000), defaultUnit: .lb)
    var setRun2 = try #require(detail2.loggedSets.first)
    setRun2.notes = "Skipped: Knee pain"
    setRun2.isCompleted = false
    try await workoutRepo.saveLoggedSet(setRun2)
    try await workoutRepo.completeWorkoutSession(id: detail2.session.id, completedAt: Date(timeIntervalSince1970: 1_701_003_600))

    // Run #3: previousRunSets must skip Run #2's uncompleted set and return Run #1's 50 lb set!
    let prevForRun3 = try await workoutRepo.previousRunSets(
        cycleTemplateId: cycle.id,
        weekNumber: 1,
        dayNumber: 1,
        exerciseId: squat.id,
        beforeRunNumber: 3
    )
    #expect(prevForRun3.count == 1)
    #expect(prevForRun3.first?.weightValue == 50.0)
}

@Test func duplicateWeekReplacesTargetWeekAndRejectsSameWeek() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let programRepo = SQLiteProgramRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()
    let row = Exercise(name: "Chest-Supported Row", category: .strength, equipmentType: .machine, movementPattern: .pullHorizontal)
    try await exerciseRepo.save(row)

    let cycle = CycleTemplate(ownerUserId: user.id, name: "GPP", weeksCount: 3, daysPerWeek: 1)
    let w1d1 = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 1, title: "W1 Day 1")
    let block = BlockTemplate(sessionTemplateId: w1d1.id, label: "A", orderIndex: 0)
    let rx = ExercisePrescription(blockTemplateId: block.id, exerciseId: row.id, orderIndex: 0)
    let set1 = SetPrescription(exercisePrescriptionId: rx.id, setNumber: 1, targetReps: 10)
    try await programRepo.saveCycleTemplate(
        FullCycleTemplate(
            cycle: cycle,
            sessions: [
                FullSessionTemplate(
                    session: w1d1,
                    blocks: [BlockWithExercises(block: block, exercises: [ExercisePrescriptionBundle(prescription: rx, exercise: row, sets: [set1])])]
                )
            ]
        )
    )

    await #expect(throws: RepositoryError.invalidOperation("Source and target week must differ.")) {
        try await programRepo.duplicateWeek(cycleTemplateId: cycle.id, sourceWeek: 1, targetWeek: 1)
    }

    // Duplicating Week 1 -> Week 2 twice must NOT produce duplicate Week 2 sessions.
    try await programRepo.duplicateWeek(cycleTemplateId: cycle.id, sourceWeek: 1, targetWeek: 2)
    try await programRepo.duplicateWeek(cycleTemplateId: cycle.id, sourceWeek: 1, targetWeek: 2)

    let fullCycle = try await programRepo.fetchFullCycleTemplate(id: cycle.id)
    let week2Sessions = fullCycle?.sessions.filter { $0.session.weekNumber == 2 } ?? []
    #expect(week2Sessions.count == 1)
}

@Test func savingEditedCycleSoftDeletesOmittedBlocksAndSessions() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let programRepo = SQLiteProgramRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()
    let press = Exercise(name: "DB Bench Press", category: .strength, equipmentType: .dumbbellPair, movementPattern: .pushHorizontal)
    try await exerciseRepo.save(press)

    let cycle = CycleTemplate(ownerUserId: user.id, name: "GPP", weeksCount: 1, daysPerWeek: 2)
    let day1 = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 1, title: "Day 1")
    let day2 = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 2, title: "Day 2")
    let block1 = BlockTemplate(sessionTemplateId: day1.id, label: "A", orderIndex: 0)
    let block2 = BlockTemplate(sessionTemplateId: day1.id, label: "B", orderIndex: 1)

    try await programRepo.saveCycleTemplate(
        FullCycleTemplate(
            cycle: cycle,
            sessions: [
                FullSessionTemplate(session: day1, blocks: [
                    BlockWithExercises(block: block1, exercises: []),
                    BlockWithExercises(block: block2, exercises: [])
                ]),
                FullSessionTemplate(session: day2, blocks: [])
            ]
        )
    )

    // Save again with Day 2 removed and Block B removed from Day 1.
    try await programRepo.saveCycleTemplate(
        FullCycleTemplate(
            cycle: cycle,
            sessions: [
                FullSessionTemplate(session: day1, blocks: [
                    BlockWithExercises(block: block1, exercises: [])
                ])
            ]
        )
    )

    let full = try await programRepo.fetchFullCycleTemplate(id: cycle.id)
    #expect(full?.sessions.count == 1)
    #expect(full?.sessions.first?.blocks.count == 1)

    // Verify soft-delete tombstones exist in SQLite (not hard-deleted).
    let tombstones = try await appDB.dbWriter.read { db in
        let deletedDays = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM session_templates WHERE id = ? AND deleted_at IS NOT NULL", arguments: [day2.id.uuidString]) ?? 0
        let deletedBlocks = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM block_templates WHERE id = ? AND deleted_at IS NOT NULL", arguments: [block2.id.uuidString]) ?? 0
        return (deletedDays, deletedBlocks)
    }
    #expect(tombstones.0 == 1)
    #expect(tombstones.1 == 1)
}

@Test func resavingVBTRecordingSoftDeletesStaleRepsCleanly() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let workoutRepo = SQLiteWorkoutRepository(database: appDB)
    let vbtRepo = SQLiteVBTRecordingRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()
    let clean = Exercise(name: "Hang Power Clean", category: .power, equipmentType: .barbell, movementPattern: .olympic)
    try await exerciseRepo.save(clean)

    let session = try await workoutRepo.startWorkoutSession(from: nil, cycleRunId: nil, ownerUserId: user.id, performedAt: Date(timeIntervalSince1970: 1_700_000_000), defaultUnit: .lb)
    let set = LoggedSet(workoutSessionId: session.session.id, exerciseId: clean.id, blockLabel: "E", exerciseOrder: 0, setNumber: 1, weightValue: 135, repsCompleted: 2, isCompleted: true)
    try await workoutRepo.saveLoggedSet(set)

    let recording = VBTSetRecording(loggedSetId: set.id, trackingMode: .barbellPlate, vbtProfile: .olympicPull, calibrationMethod: .plateDiameter, calibrationValueMm: 450, fps: 120, trackingStatus: .pendingRefinement, deviceModel: "iPhone 11")
    let initialRep = VBTRep(vbtSetRecordingId: recording.id, repNumber: 1, startTimestampSec: 0, peakTimestampSec: 0.4, endTimestampSec: 0.8, meanVelocityMps: 1.0, peakVelocityMps: 1.4, romCm: 70, concentricDurationMs: 800, eccentricDurationMs: 0)
    try await vbtRepo.saveRecording(recording, reps: [initialRep])

    // Post-stop 120fps refinement replaces initialRep with 2 refined reps.
    var refinedRecording = recording
    refinedRecording.trackingStatus = .ok
    let refined1 = VBTRep(vbtSetRecordingId: recording.id, repNumber: 1, startTimestampSec: 0, peakTimestampSec: 0.35, endTimestampSec: 0.75, meanVelocityMps: 1.05, peakVelocityMps: 1.45, romCm: 72, concentricDurationMs: 750, eccentricDurationMs: 0)
    let refined2 = VBTRep(vbtSetRecordingId: recording.id, repNumber: 2, startTimestampSec: 2.0, peakTimestampSec: 2.38, endTimestampSec: 2.8, meanVelocityMps: 0.99, peakVelocityMps: 1.38, romCm: 71, concentricDurationMs: 800, eccentricDurationMs: 900)
    try await vbtRepo.saveRecording(refinedRecording, reps: [refined1, refined2])

    let loaded = try await vbtRepo.fetchRecordings(for: set.id)
    #expect(loaded.count == 1)
    #expect(loaded.first?.reps.count == 2)
    #expect(loaded.first?.reps.map(\.id) == [refined1.id, refined2.id])
}
