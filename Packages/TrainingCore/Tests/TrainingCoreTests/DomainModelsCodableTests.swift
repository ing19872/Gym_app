import Foundation
import Testing
@testable import TrainingCore

private let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)

@Test func userProfileRoundTripsThroughJSONWithDefaults() throws {
    let defaultUser = UserProfile(displayName: "Ing", preferredWeightUnit: .lb, heightCm: 175.0)
    #expect(defaultUser.role == .athlete)
    #expect(defaultUser.videoStorageCapMB == 5120)
    #expect(defaultUser.videoRetentionDays == 30)
    #expect(defaultUser.deletedAt == nil)

    let user = UserProfile(
        displayName: "Ing",
        preferredWeightUnit: .lb,
        heightCm: 175.0,
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let decoded = try roundTrip(user)
    #expect(decoded == user)
}

@Test func exerciseAndProgramTemplatesRoundTripThroughJSON() throws {
    let userId = UUID()
    let exercise = Exercise(
        ownerUserId: nil,
        name: "Hang Power Clean",
        category: .power,
        equipmentType: .barbell,
        movementPattern: .olympic,
        isUnilateral: false,
        defaultMetric: .reps,
        defaultVbtMode: .barbellPlate,
        vbtProfile: .olympicPull,
        isCustom: false,
        notes: "Good technique only",
        createdAt: fixedDate,
        updatedAt: fixedDate
    )

    let program = Program(
        ownerUserId: userId,
        name: "4x3-Week S&C Macrocycle",
        description: "Strength & conditioning",
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let cycle = CycleTemplate(
        ownerUserId: userId,
        programId: program.id,
        name: "GPP",
        orderIndex: 0,
        weeksCount: 3,
        daysPerWeek: 3,
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let session = SessionTemplate(
        ownerUserId: userId,
        cycleTemplateId: cycle.id,
        weekNumber: 1,
        dayNumber: 2,
        title: "Day 2",
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let block = BlockTemplate(
        sessionTemplateId: session.id,
        label: "E",
        orderIndex: 4,
        blockType: .superset,
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let prescription = ExercisePrescription(
        blockTemplateId: block.id,
        exerciseId: exercise.id,
        orderIndex: 0,
        tempo: "5-3-X-0",
        cues: "Explode up",
        restSeconds: 120,
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let backoffSet = SetPrescription(
        exercisePrescriptionId: prescription.id,
        setNumber: 5,
        setRole: .backoff,
        targetReps: 2,
        repsScope: .total,
        isAmrap: false,
        targetRpe: 8.0,
        loadPrescriptionType: .percentTopSet,
        loadPercentage: 90.0,
        loadHint: "-10% from 2RM",
        createdAt: fixedDate,
        updatedAt: fixedDate
    )

    let kbExercise = Exercise(
        name: "Kettlebell Swing",
        category: .power,
        equipmentType: .kettlebell,
        movementPattern: .hinge,
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let trxExercise = Exercise(
        name: "Suspension Row",
        category: .strength,
        equipmentType: .suspension,
        movementPattern: .pullHorizontal,
        createdAt: fixedDate,
        updatedAt: fixedDate
    )

    #expect(try roundTrip(exercise) == exercise)
    #expect(try roundTrip(kbExercise) == kbExercise)
    #expect(try roundTrip(trxExercise) == trxExercise)
    #expect(try roundTrip(program) == program)
    #expect(try roundTrip(cycle) == cycle)
    #expect(try roundTrip(session) == session)
    #expect(try roundTrip(block) == block)
    #expect(try roundTrip(prescription) == prescription)
    #expect(try roundTrip(backoffSet) == backoffSet)
}

@Test func workoutLogsVBTModelsAndAnalyticsDTOsRoundTripThroughJSON() throws {
    let userId = UUID()
    let cycleId = UUID()
    let exerciseId = UUID()

    let run = CycleRun(
        ownerUserId: userId,
        cycleTemplateId: cycleId,
        runNumber: 2,
        startedAt: fixedDate,
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let session = WorkoutSession(
        ownerUserId: userId,
        cycleRunId: run.id,
        sessionTemplateId: UUID(),
        weekNumber: 1,
        dayNumber: 2,
        titleSnapshot: "Day 2",
        performedAt: fixedDate,
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let loggedSet = LoggedSet(
        workoutSessionId: session.id,
        exerciseId: exerciseId,
        blockLabel: "E",
        exerciseOrder: 0,
        setNumber: 2,
        setRole: .topSetRM,
        weightValue: 225.0,
        weightUnit: .lb,
        isPerHand: false,
        repsCompleted: 2,
        repsScope: .total,
        heightValue: 24.0,
        heightUnit: .inches,
        rpeActual: 8.5,
        isCompleted: true,
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    #expect(LengthUnit.inches.rawValue == "in")
    #expect(LengthUnit.centimetres.rawValue == "cm")
    let recording = VBTSetRecording(
        loggedSetId: loggedSet.id,
        limbSide: .left,
        trackingMode: .coremlObject,
        vbtProfile: .olympicPull,
        calibrationMethod: .lidarOneshot,
        calibrationValueMm: nil,
        fps: 120,
        videoLocalPath: "clips/test.mov",
        rawTrajectoryPath: "clips/test.json",
        meanVelocityMps: 1.08,
        peakVelocityMps: 1.52,
        velocityLossPct: 6.4,
        meanRomCm: 72.0,
        tripodMovedWarning: false,
        trackingStatus: .ok,
        deviceModel: "iPad Pro M2",
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let rep = VBTRep(
        vbtSetRecordingId: recording.id,
        repNumber: 1,
        startTimestampSec: 1.2,
        peakTimestampSec: 1.65,
        endTimestampSec: 1.9,
        meanVelocityMps: 1.12,
        peakVelocityMps: 1.52,
        romCm: 72.0,
        concentricDurationMs: 700,
        eccentricDurationMs: 950,
        barPath: [BarPathPoint(xMeters: 0.0, yMeters: 0.0), BarPathPoint(xMeters: 0.02, yMeters: 0.72)],
        isExcluded: false,
        createdAt: fixedDate,
        updatedAt: fixedDate
    )
    let delta = VelocityDeltaSummary(
        targetLoadKg: 43.09,
        previousMeanMps: 1.02,
        currentMeanMps: 1.11,
        deltaMps: 0.09,
        percentChange: 8.82,
        summaryText: "+0.09 m/s (+8.8%) faster"
    )
    let summary = CycleSummaryDTO(
        cycleRunId: run.id,
        cycleName: "GPP",
        runNumber: 2,
        completedSessions: 4,
        plannedSessions: 9,
        totalVolumeKg: 12500.0
    )
    let trend = ExerciseTrendDTO(
        exerciseId: exerciseId,
        exerciseName: "Hang Power Clean",
        bestEstimated1RMKg: 112.5,
        latestVelocityDelta: delta,
        leftRightAsymmetryPct: 4.2
    )

    #expect(try roundTrip(run) == run)
    #expect(try roundTrip(session) == session)
    #expect(try roundTrip(loggedSet) == loggedSet)
    #expect(try roundTrip(recording) == recording)
    #expect(try roundTrip(rep) == rep)
    #expect(try roundTrip(summary) == summary)
    #expect(try roundTrip(trend) == trend)
}

private func roundTrip<T: Codable>(_ value: T) throws -> T {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let data = try encoder.encode(value)
    return try decoder.decode(T.self, from: data)
}
