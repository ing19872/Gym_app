import Foundation
import GRDB
import Testing
import TrainingCore
@testable import Persistence

@Test func allThirteenRecordsRoundTripThroughSQLiteCleanly() throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let now = Date(timeIntervalSince1970: 1_700_000_000)

    let user = UserProfile(displayName: "Ing", preferredWeightUnit: .lb, heightCm: 175.0, createdAt: now, updatedAt: now)
    let exercise = Exercise(
        ownerUserId: user.id,
        name: "2-DB Drop Box Jump",
        category: .plyometric,
        equipmentType: .dumbbellPair,
        movementPattern: .jump,
        isUnilateral: false,
        defaultMetric: .reps,
        defaultVbtMode: .dumbbellPose,
        vbtProfile: .jump,
        isCustom: false,
        notes: "Hold 10-20 lb each",
        createdAt: now,
        updatedAt: now
    )
    let program = Program(ownerUserId: user.id, name: "4x3-Week S&C", description: "Macrocycle", createdAt: now, updatedAt: now)
    let cycle = CycleTemplate(ownerUserId: user.id, programId: program.id, name: "GPP", orderIndex: 0, weeksCount: 3, daysPerWeek: 3, createdAt: now, updatedAt: now)
    let sessionTemplate = SessionTemplate(ownerUserId: user.id, cycleTemplateId: cycle.id, weekNumber: 1, dayNumber: 2, title: "Day 2", createdAt: now, updatedAt: now)
    let block = BlockTemplate(sessionTemplateId: sessionTemplate.id, label: "E", orderIndex: 4, blockType: .superset, createdAt: now, updatedAt: now)
    let exerciseRx = ExercisePrescription(blockTemplateId: block.id, exerciseId: exercise.id, orderIndex: 1, tempo: "X", cues: "Land soft", restSeconds: 90, createdAt: now, updatedAt: now)
    let setRx = SetPrescription(
        exercisePrescriptionId: exerciseRx.id,
        setNumber: 1,
        setRole: .backoff,
        targetReps: 2,
        repsScope: .total,
        isAmrap: false,
        targetRpe: 8.0,
        loadPrescriptionType: .percentTopSet,
        loadPercentage: 90.0,
        loadHint: "-10% from 2RM",
        createdAt: now,
        updatedAt: now
    )
    let run = CycleRun(ownerUserId: user.id, cycleTemplateId: cycle.id, runNumber: 1, startedAt: now, createdAt: now, updatedAt: now)
    let workout = WorkoutSession(
        ownerUserId: user.id,
        cycleRunId: run.id,
        sessionTemplateId: sessionTemplate.id,
        weekNumber: 1,
        dayNumber: 2,
        titleSnapshot: "Day 2",
        performedAt: now,
        createdAt: now,
        updatedAt: now
    )
    let loggedSet = LoggedSet(
        workoutSessionId: workout.id,
        exerciseId: exercise.id,
        blockLabel: "E",
        exerciseOrder: 1,
        setNumber: 1,
        setRole: .working,
        weightValue: 15.0,
        weightUnit: .lb,
        isPerHand: true,
        repsCompleted: 1,
        repsScope: .total,
        heightValue: 24.0,
        heightUnit: .inches,
        rpeActual: 7.5,
        isCompleted: true,
        completedAt: now,
        createdAt: now,
        updatedAt: now
    )
    let recording = VBTSetRecording(
        loggedSetId: loggedSet.id,
        limbSide: .bilateral,
        trackingMode: .dumbbellPose,
        vbtProfile: .jump,
        calibrationMethod: .lidarOneshot,
        fps: 120,
        videoLocalPath: "clips/jump.mov",
        keepVideoForever: true,
        rawTrajectoryPath: "clips/jump.json",
        meanVelocityMps: 1.32,
        peakVelocityMps: 1.85,
        velocityLossPct: 0.0,
        meanRomCm: 54.0,
        tripodMovedWarning: false,
        trackingStatus: .ok,
        deviceModel: "iPad Pro M2",
        createdAt: now,
        updatedAt: now
    )
    let rep = VBTRep(
        vbtSetRecordingId: recording.id,
        repNumber: 1,
        startTimestampSec: 0.8,
        peakTimestampSec: 1.1,
        endTimestampSec: 1.35,
        meanVelocityMps: 1.32,
        peakVelocityMps: 1.85,
        romCm: 54.0,
        concentricDurationMs: 550,
        eccentricDurationMs: 420,
        barPath: [BarPathPoint(xMeters: 0.0, yMeters: 0.0), BarPathPoint(xMeters: 0.01, yMeters: 0.54)],
        isExcluded: false,
        createdAt: now,
        updatedAt: now
    )

    try appDB.dbWriter.write { db in
        try UserRecord(from: user).insert(db)
        try ExerciseRecord(from: exercise).insert(db)
        try ProgramRecord(from: program).insert(db)
        try CycleTemplateRecord(from: cycle).insert(db)
        try SessionTemplateRecord(from: sessionTemplate).insert(db)
        try BlockTemplateRecord(from: block).insert(db)
        try ExercisePrescriptionRecord(from: exerciseRx).insert(db)
        try SetPrescriptionRecord(from: setRx).insert(db)
        try CycleRunRecord(from: run).insert(db)
        try WorkoutSessionRecord(from: workout).insert(db)
        try LoggedSetRecord(from: loggedSet).insert(db)
        try VBTSetRecordingRecord(from: recording).insert(db)
        try VBTRepRecord(from: rep).insert(db)
    }

    try appDB.dbWriter.read { db in
        let fetchedUser = try UserRecord.fetchOne(db, key: user.id.uuidString)?.toDomain()
        let fetchedExercise = try ExerciseRecord.fetchOne(db, key: exercise.id.uuidString)?.toDomain()
        let fetchedProgram = try ProgramRecord.fetchOne(db, key: program.id.uuidString)?.toDomain()
        let fetchedCycle = try CycleTemplateRecord.fetchOne(db, key: cycle.id.uuidString)?.toDomain()
        let fetchedSessionTemplate = try SessionTemplateRecord.fetchOne(db, key: sessionTemplate.id.uuidString)?.toDomain()
        let fetchedBlock = try BlockTemplateRecord.fetchOne(db, key: block.id.uuidString)?.toDomain()
        let fetchedExerciseRx = try ExercisePrescriptionRecord.fetchOne(db, key: exerciseRx.id.uuidString)?.toDomain()
        let fetchedSetRx = try SetPrescriptionRecord.fetchOne(db, key: setRx.id.uuidString)?.toDomain()
        let fetchedRun = try CycleRunRecord.fetchOne(db, key: run.id.uuidString)?.toDomain()
        let fetchedWorkout = try WorkoutSessionRecord.fetchOne(db, key: workout.id.uuidString)?.toDomain()
        let fetchedLoggedSet = try LoggedSetRecord.fetchOne(db, key: loggedSet.id.uuidString)?.toDomain()
        let fetchedRecording = try VBTSetRecordingRecord.fetchOne(db, key: recording.id.uuidString)?.toDomain()
        let fetchedRep = try VBTRepRecord.fetchOne(db, key: rep.id.uuidString)?.toDomain()

        #expect(fetchedUser == user)
        #expect(fetchedExercise == exercise)
        #expect(fetchedProgram == program)
        #expect(fetchedCycle == cycle)
        #expect(fetchedSessionTemplate == sessionTemplate)
        #expect(fetchedBlock == block)
        #expect(fetchedExerciseRx == exerciseRx)
        #expect(fetchedSetRx == setRx)
        #expect(fetchedRun == run)
        #expect(fetchedWorkout == workout)
        #expect(fetchedLoggedSet == loggedSet)
        #expect(fetchedRecording == recording)
        #expect(fetchedRep == rep)
    }
}

@Test func preservesSubSecondTimestampsAcrossSQLiteRoundTrip() throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let subSecondDate = Date(timeIntervalSince1970: 1_700_000_000.456)
    let user = UserProfile(displayName: "Ing", createdAt: subSecondDate, updatedAt: subSecondDate)

    try appDB.dbWriter.write { db in
        try UserRecord(from: user).insert(db)
    }

    let fetched = try appDB.dbWriter.read { db in
        try UserRecord.fetchOne(db, key: user.id.uuidString)?.toDomain()
    }
    #expect(fetched != nil)
    #expect(abs((fetched?.createdAt.timeIntervalSince1970 ?? 0) - subSecondDate.timeIntervalSince1970) < 0.001)
}

@Test func openOnDiskEnablesWALModeAndReopensIdempotently() throws {
    let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("GymAppPersistenceTest-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: tempDir) }
    let dbURL = tempDir.appendingPathComponent("nested/gym.sqlite")

    let firstOpen = try AppDatabase.openOnDisk(at: dbURL)
    let journalMode = try firstOpen.dbWriter.read { db in
        try String.fetchOne(db, sql: "PRAGMA journal_mode")
    }
    #expect(journalMode?.lowercased() == "wal")

    // Reopening the migrated on-disk DB must succeed cleanly without re-running v1_initial.
    let secondOpen = try AppDatabase.openOnDisk(at: dbURL)
    let tableCount = try secondOpen.dbWriter.read { db in
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'logged_sets'")
    }
    #expect(tableCount == 1)
}
