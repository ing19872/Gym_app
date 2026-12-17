import Foundation
import Testing
@testable import TrainingCore

@Test func instantiatesSupersetWithMismatchedSetCountsAndPerHandFlags() {
    let userId = UUID()
    let cycleId = UUID()
    let runId = UUID()
    let performedAt = Date(timeIntervalSince1970: 1_700_000_000)

    let sessionTemplate = SessionTemplate(
        ownerUserId: userId,
        cycleTemplateId: cycleId,
        weekNumber: 1,
        dayNumber: 2,
        title: "Day 2"
    )
    let blockE = BlockTemplate(
        sessionTemplateId: sessionTemplate.id,
        label: "E",
        orderIndex: 4,
        blockType: .superset
    )

    let hangClean = Exercise(
        name: "Hang Power Clean",
        category: .power,
        equipmentType: .barbell,
        movementPattern: .olympic,
        defaultVbtMode: .barbellPlate,
        vbtProfile: .olympicPull
    )
    let dropJump = Exercise(
        name: "2-DB Drop Box Jump",
        category: .plyometric,
        equipmentType: .dumbbellPair,
        movementPattern: .jump,
        defaultVbtMode: .dumbbellPose,
        vbtProfile: .jump
    )

    let cleanPrescription = ExercisePrescription(blockTemplateId: blockE.id, exerciseId: hangClean.id, orderIndex: 0)
    let jumpPrescription = ExercisePrescription(blockTemplateId: blockE.id, exerciseId: dropJump.id, orderIndex: 1)

    let cleanSets = (1...8).map { setNum in
        SetPrescription(
            exercisePrescriptionId: cleanPrescription.id,
            setNumber: setNum,
            setRole: setNum == 1 ? .barOnly : .build,
            targetReps: setNum == 1 ? 8 : 3,
            repsScope: .total
        )
    }
    let jumpSets = (1...7).map { setNum in
        SetPrescription(
            exercisePrescriptionId: jumpPrescription.id,
            setNumber: setNum,
            setRole: .working,
            targetReps: 1,
            repsScope: .total
        )
    }

    let bundle = BlockWithExercises(
        block: blockE,
        exercises: [
            ExercisePrescriptionBundle(prescription: cleanPrescription, exercise: hangClean, sets: cleanSets),
            ExercisePrescriptionBundle(prescription: jumpPrescription, exercise: dropJump, sets: jumpSets)
        ]
    )

    let (session, loggedSets) = SessionInstantiator.instantiate(
        sessionTemplate: sessionTemplate,
        blocks: [bundle],
        cycleRunId: runId,
        ownerUserId: userId,
        performedAt: performedAt,
        defaultUnit: .lb
    )

    #expect(session.titleSnapshot == "Day 2")
    #expect(session.cycleRunId == runId)
    #expect(session.sessionTemplateId == sessionTemplate.id)
    #expect(session.weekNumber == 1)
    #expect(session.dayNumber == 2)
    #expect(loggedSets.count == 15)

    let loggedCleanSets = loggedSets.filter { $0.blockLabel == "E" && $0.exerciseOrder == 0 }
    let loggedJumpSets = loggedSets.filter { $0.blockLabel == "E" && $0.exerciseOrder == 1 }
    #expect(loggedCleanSets.count == 8)
    #expect(loggedJumpSets.count == 7)
    #expect(loggedCleanSets.first?.setRole == .barOnly)
    #expect(loggedCleanSets.allSatisfy { !$0.isPerHand && !$0.isCompleted && $0.weightUnit == .lb })
    #expect(loggedJumpSets.allSatisfy { $0.isPerHand && !$0.isCompleted })
}

@Test func sortsOutOfOrderBlocksAndSupportsStandaloneSessions() {
    let userId = UUID()
    let sessionTemplate = SessionTemplate(
        ownerUserId: userId,
        cycleTemplateId: nil,
        weekNumber: nil,
        dayNumber: nil,
        title: "Custom Push Session"
    )
    let blockB = BlockTemplate(sessionTemplateId: sessionTemplate.id, label: "B", orderIndex: 1, blockType: .straight)
    let blockA = BlockTemplate(sessionTemplateId: sessionTemplate.id, label: "A", orderIndex: 0, blockType: .straight)
    let bench = Exercise(name: "Bench Press", category: .strength, equipmentType: .barbell, movementPattern: .pushHorizontal)
    let rxA = ExercisePrescription(blockTemplateId: blockA.id, exerciseId: bench.id, orderIndex: 0)
    let rxB = ExercisePrescription(blockTemplateId: blockB.id, exerciseId: bench.id, orderIndex: 0)

    let setsA = [
        SetPrescription(exercisePrescriptionId: rxA.id, setNumber: 2, targetReps: 5),
        SetPrescription(exercisePrescriptionId: rxA.id, setNumber: 1, targetReps: 5)
    ]
    let setsB = [
        SetPrescription(exercisePrescriptionId: rxB.id, setNumber: 1, targetReps: 8)
    ]

    let (session, loggedSets) = SessionInstantiator.instantiate(
        sessionTemplate: sessionTemplate,
        blocks: [
            BlockWithExercises(block: blockB, exercises: [ExercisePrescriptionBundle(prescription: rxB, exercise: bench, sets: setsB)]),
            BlockWithExercises(block: blockA, exercises: [ExercisePrescriptionBundle(prescription: rxA, exercise: bench, sets: setsA)])
        ],
        cycleRunId: nil,
        ownerUserId: userId,
        performedAt: Date(timeIntervalSince1970: 1_700_000_000),
        defaultUnit: .kg
    )

    #expect(session.cycleRunId == nil)
    #expect(session.weekNumber == nil)
    #expect(loggedSets.map(\.blockLabel) == ["A", "A", "B"])
    #expect(loggedSets.map(\.setNumber) == [1, 2, 1])
}
