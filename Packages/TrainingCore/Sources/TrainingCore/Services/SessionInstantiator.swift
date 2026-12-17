import Foundation

public struct ExercisePrescriptionBundle: Equatable, Hashable, Sendable {
    public let prescription: ExercisePrescription
    public let exercise: Exercise
    public let sets: [SetPrescription]

    public init(
        prescription: ExercisePrescription,
        exercise: Exercise,
        sets: [SetPrescription]
    ) {
        self.prescription = prescription
        self.exercise = exercise
        self.sets = sets
    }
}

public struct BlockWithExercises: Equatable, Hashable, Sendable {
    public let block: BlockTemplate
    public let exercises: [ExercisePrescriptionBundle]

    public init(
        block: BlockTemplate,
        exercises: [ExercisePrescriptionBundle]
    ) {
        self.block = block
        self.exercises = exercises
    }
}

public enum SessionInstantiator: Sendable {
    public static func instantiate(
        sessionTemplate: SessionTemplate,
        blocks: [BlockWithExercises],
        cycleRunId: UUID?,
        ownerUserId: UUID,
        performedAt: Date,
        defaultUnit: WeightUnit
    ) -> (WorkoutSession, [LoggedSet]) {
        let session = WorkoutSession(
            ownerUserId: ownerUserId,
            cycleRunId: cycleRunId,
            sessionTemplateId: sessionTemplate.id,
            weekNumber: sessionTemplate.weekNumber,
            dayNumber: sessionTemplate.dayNumber,
            titleSnapshot: sessionTemplate.title,
            performedAt: performedAt
        )

        var loggedSets: [LoggedSet] = []

        let orderedBlocks = blocks.sorted { $0.block.orderIndex < $1.block.orderIndex }
        for blockBundle in orderedBlocks {
            let orderedExercises = blockBundle.exercises.sorted {
                $0.prescription.orderIndex < $1.prescription.orderIndex
            }
            for exerciseBundle in orderedExercises {
                let isPerHand = exerciseBundle.exercise.equipmentType == .dumbbellPair
                let orderedSets = exerciseBundle.sets.sorted { $0.setNumber < $1.setNumber }

                for setRx in orderedSets {
                    let loggedSet = LoggedSet(
                        workoutSessionId: session.id,
                        exerciseId: exerciseBundle.exercise.id,
                        blockLabel: blockBundle.block.label,
                        exerciseOrder: exerciseBundle.prescription.orderIndex,
                        setNumber: setRx.setNumber,
                        setRole: setRx.setRole,
                        weightUnit: defaultUnit,
                        isPerHand: isPerHand,
                        repsScope: setRx.repsScope,
                        isCompleted: false
                    )
                    loggedSets.append(loggedSet)
                }
            }
        }

        return (session, loggedSets)
    }
}
