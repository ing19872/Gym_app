import Foundation
import Observation
import Persistence
import TrainingCore

public struct ExerciseSlotKey: Hashable, Sendable {
    public let blockLabel: String
    public let exerciseId: UUID

    public init(blockLabel: String, exerciseId: UUID) {
        self.blockLabel = blockLabel
        self.exerciseId = exerciseId
    }
}

public struct ActiveExerciseGroup: Identifiable, Sendable {
    public let id: ExerciseSlotKey
    public let blockLabel: String
    public let exerciseOrder: Int
    public let exercise: Exercise
    public let prescription: ExercisePrescription?
    public let setPrescriptions: [Int: SetPrescription]
    public let sets: [LoggedSet]

    public var isVBTPrimary: Bool {
        exercise.defaultVbtMode != .none
    }

    public var isJumpMovement: Bool {
        exercise.movementPattern == .jump || exercise.category == .plyometric
    }
}

public struct ActiveBlockGroup: Identifiable, Sendable {
    public var id: String { label }
    public let label: String
    public let blockType: BlockType
    public let exercises: [ActiveExerciseGroup]
}

@MainActor
@Observable
public final class ActiveWorkoutViewModel {
    private let workoutRepository: any WorkoutRepository
    private let exerciseRepository: any ExerciseRepository
    private let vbtRecordingRepository: any VBTRecordingRepository

    public private(set) var session: WorkoutSession?
    public private(set) var cycleRun: CycleRun?
    public private(set) var loggedSets: [LoggedSet] = []
    public private(set) var exercisesById: [UUID: Exercise] = [:]
    public private(set) var blockTypesByLabel: [String: BlockType] = [:]
    public private(set) var prescriptionsBySlot: [ExerciseSlotKey: ExercisePrescriptionBundle] = [:]
    public private(set) var previousSetsByExercise: [UUID: [LoggedSet]] = [:]
    public private(set) var vbtRecordingsBySetId: [UUID: [VBTSetRecording]] = [:]
    public private(set) var skippedReasonsBySlot: [ExerciseSlotKey: String] = [:]
    public private(set) var displayUnitBySlot: [ExerciseSlotKey: WeightUnit] = [:]
    public private(set) var isFinished: Bool = false
    public var errorMessage: String?

    public var blockGroups: [ActiveBlockGroup] {
        var blockOrder: [String] = []
        for set in loggedSets where !blockOrder.contains(set.blockLabel) {
            blockOrder.append(set.blockLabel)
        }

        return blockOrder.map { label in
            let setsInBlock = loggedSets.filter { $0.blockLabel == label }
            var seenKeys: [ExerciseSlotKey] = []
            for set in setsInBlock {
                let key = ExerciseSlotKey(blockLabel: label, exerciseId: set.exerciseId)
                if !seenKeys.contains(key) {
                    seenKeys.append(key)
                }
            }

            let exerciseGroups: [ActiveExerciseGroup] = seenKeys.compactMap { key in
                guard let exercise = exercisesById[key.exerciseId] else { return nil }
                let setsForEx = setsInBlock
                    .filter { $0.exerciseId == key.exerciseId }
                    .sorted { $0.setNumber < $1.setNumber }
                let bundle = prescriptionsBySlot[key]
                let rxMap = Dictionary(uniqueKeysWithValues: (bundle?.sets ?? []).map { ($0.setNumber, $0) })
                return ActiveExerciseGroup(
                    id: key,
                    blockLabel: label,
                    exerciseOrder: setsForEx.first?.exerciseOrder ?? 0,
                    exercise: exercise,
                    prescription: bundle?.prescription,
                    setPrescriptions: rxMap,
                    sets: setsForEx
                )
            }
            .sorted { $0.exerciseOrder < $1.exerciseOrder }

            return ActiveBlockGroup(
                label: label,
                blockType: blockTypesByLabel[label] ?? (exerciseGroups.count > 1 ? .superset : .straight),
                exercises: exerciseGroups
            )
        }
    }

    public init(
        workoutRepository: any WorkoutRepository,
        exerciseRepository: any ExerciseRepository,
        vbtRecordingRepository: any VBTRecordingRepository
    ) {
        self.workoutRepository = workoutRepository
        self.exerciseRepository = exerciseRepository
        self.vbtRecordingRepository = vbtRecordingRepository
    }

    public func startSession(
        from template: FullSessionTemplate?,
        cycleRun: CycleRun?,
        ownerUserId: UUID,
        defaultUnit: WeightUnit,
        performedAt: Date = Date()
    ) async throws {
        self.cycleRun = cycleRun

        let detail = try await workoutRepository.startWorkoutSession(
            from: template?.session.id,
            cycleRunId: cycleRun?.id,
            ownerUserId: ownerUserId,
            performedAt: performedAt,
            defaultUnit: defaultUnit
        )

        self.session = detail.session
        self.loggedSets = detail.loggedSets
        self.exercisesById = [:]
        self.blockTypesByLabel = [:]
        self.prescriptionsBySlot = [:]
        self.previousSetsByExercise = [:]
        self.vbtRecordingsBySetId = [:]
        self.skippedReasonsBySlot = [:]
        self.displayUnitBySlot = [:]
        self.isFinished = false

        if let template {
            for blockBundle in template.blocks {
                blockTypesByLabel[blockBundle.block.label] = blockBundle.block.blockType
                for exBundle in blockBundle.exercises {
                    exercisesById[exBundle.exercise.id] = exBundle.exercise
                    let key = ExerciseSlotKey(blockLabel: blockBundle.block.label, exerciseId: exBundle.exercise.id)
                    prescriptionsBySlot[key] = exBundle
                }
            }
        }

        // Load previous-run reference sets for every exercise in this session.
        let uniqueExerciseIds = Set(detail.loggedSets.map(\.exerciseId))
        for exerciseId in uniqueExerciseIds {
            let previous = try await workoutRepository.previousRunSets(
                cycleTemplateId: cycleRun?.cycleTemplateId ?? template?.session.cycleTemplateId,
                weekNumber: detail.session.weekNumber,
                dayNumber: detail.session.dayNumber,
                exerciseId: exerciseId,
                beforeRunNumber: cycleRun?.runNumber
            )
            previousSetsByExercise[exerciseId] = previous
        }
    }

    public func updateSet(_ updated: LoggedSet) async throws {
        guard let index = loggedSets.firstIndex(where: { $0.id == updated.id }) else { return }
        loggedSets[index] = updated
        try await workoutRepository.saveLoggedSet(updated)

        if updated.setRole == .topSetRM, let weight = updated.weightValue, weight > 0 {
            try await autoFillBackoffSets(from: updated)
        }
    }

    /// Atomically mutates the latest in-memory `LoggedSet` by ID to prevent stale SwiftUI render snapshots from clobbering concurrent edits.
    public func updateSet(id: UUID, mutate: (inout LoggedSet) -> Void) async {
        guard let index = loggedSets.firstIndex(where: { $0.id == id }) else { return }
        var latest = loggedSets[index]
        mutate(&latest)
        loggedSets[index] = latest

        do {
            try await workoutRepository.saveLoggedSet(latest)
            if latest.setRole == .topSetRM, let weight = latest.weightValue, weight > 0 {
                try await autoFillBackoffSets(from: latest)
            }
            errorMessage = nil
        } catch {
            errorMessage = "Could not save set: \(error.localizedDescription)"
        }
    }

    public func toggleSetCompleted(setId: UUID) async throws {
        guard let index = loggedSets.firstIndex(where: { $0.id == setId }) else { return }
        var set = loggedSets[index]
        set.isCompleted.toggle()
        set.completedAt = set.isCompleted ? Date() : nil

        // If completing a set with no reps/duration entered yet, default to its prescribed target so logging stays 1 tap.
        if set.isCompleted {
            let key = ExerciseSlotKey(blockLabel: set.blockLabel, exerciseId: set.exerciseId)
            if let rx = prescriptionsBySlot[key]?.sets.first(where: { $0.setNumber == set.setNumber }) {
                if set.repsCompleted == nil, let targetReps = rx.targetReps {
                    set.repsCompleted = targetReps
                }
                if set.durationSeconds == nil, let targetDuration = rx.targetDurationMinSec {
                    set.durationSeconds = targetDuration
                }
            }
        }

        loggedSets[index] = set
        try await workoutRepository.saveLoggedSet(set)

        if set.isCompleted, set.setRole == .topSetRM, let weight = set.weightValue, weight > 0 {
            try await autoFillBackoffSets(from: set)
        }
    }

    /// Copies Set 1's weight and unit into every remaining set of `(blockLabel, exerciseId)` and persists them.
    public func fillRemainingSetsWithFirstSetWeight(blockLabel: String, exerciseId: UUID) async throws {
        let matching = loggedSets
            .filter { $0.blockLabel == blockLabel && $0.exerciseId == exerciseId }
            .sorted { $0.setNumber < $1.setNumber }
        guard matching.count > 1,
              let first = matching.first,
              let weight = first.weightValue,
              weight.isFinite,
              weight > 0 else {
            return
        }

        for target in matching.dropFirst() {
            await updateSet(id: target.id) {
                $0.weightValue = weight
                $0.weightUnit = first.weightUnit
            }
        }
    }

    public func skipExercise(blockLabel: String, exerciseId: UUID, reason: String) async throws {
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalReason = trimmed.isEmpty ? "Skipped" : trimmed
        let key = ExerciseSlotKey(blockLabel: blockLabel, exerciseId: exerciseId)
        skippedReasonsBySlot[key] = finalReason

        for idx in loggedSets.indices {
            if loggedSets[idx].blockLabel == blockLabel,
               loggedSets[idx].exerciseId == exerciseId,
               !loggedSets[idx].isCompleted {
                loggedSets[idx].notes = "Skipped: \(finalReason)"
                try await workoutRepository.saveLoggedSet(loggedSets[idx])
            }
        }
    }

    public func skippedReason(blockLabel: String, exerciseId: UUID) -> String? {
        skippedReasonsBySlot[ExerciseSlotKey(blockLabel: blockLabel, exerciseId: exerciseId)]
    }

    public func addExercise(_ exercise: Exercise, defaultUnit: WeightUnit) async throws {
        guard let session else { return }
        exercisesById[exercise.id] = exercise

        let existingLabels = Set(loggedSets.map(\.blockLabel))
        var nextIndex = existingLabels.count
        while existingLabels.contains(ProgramsViewModel.blockLabel(for: nextIndex)) {
            nextIndex += 1
        }
        let nextLabel = ProgramsViewModel.blockLabel(for: nextIndex)
        blockTypesByLabel[nextLabel] = .straight

        let newSet = LoggedSet(
            workoutSessionId: session.id,
            exerciseId: exercise.id,
            blockLabel: nextLabel,
            exerciseOrder: 0,
            setNumber: 1,
            setRole: .working,
            weightUnit: defaultUnit,
            isPerHand: exercise.equipmentType == .dumbbellPair,
            repsScope: exercise.isUnilateral ? .each : .total,
            isCompleted: false
        )
        loggedSets.append(newSet)
        try await workoutRepository.saveLoggedSet(newSet)

        if previousSetsByExercise[exercise.id] == nil {
            let previous = try await workoutRepository.previousRunSets(
                cycleTemplateId: cycleRun?.cycleTemplateId,
                weekNumber: session.weekNumber,
                dayNumber: session.dayNumber,
                exerciseId: exercise.id,
                beforeRunNumber: cycleRun?.runNumber
            )
            previousSetsByExercise[exercise.id] = previous
        }
    }

    public func addSet(blockLabel: String, exerciseId: UUID, defaultUnit: WeightUnit) async throws {
        guard let session, let exercise = exercisesById[exerciseId] else { return }
        let existing = loggedSets.filter { $0.blockLabel == blockLabel && $0.exerciseId == exerciseId }
        let nextNum = (existing.map(\.setNumber).max() ?? 0) + 1
        let prev = existing.max(by: { $0.setNumber < $1.setNumber })

        let newSet = LoggedSet(
            workoutSessionId: session.id,
            exerciseId: exerciseId,
            blockLabel: blockLabel,
            exerciseOrder: prev?.exerciseOrder ?? 0,
            setNumber: nextNum,
            setRole: prev?.setRole ?? .working,
            weightValue: prev?.weightValue,
            weightUnit: prev?.weightUnit ?? defaultUnit,
            isPerHand: prev?.isPerHand ?? (exercise.equipmentType == .dumbbellPair),
            repsScope: prev?.repsScope ?? (exercise.isUnilateral ? .each : .total),
            heightValue: prev?.heightValue,
            heightUnit: prev?.heightUnit,
            isCompleted: false
        )
        loggedSets.append(newSet)
        try await workoutRepository.saveLoggedSet(newSet)
    }

    public func attachVBTRecording(_ recording: VBTSetRecording) {
        var list = vbtRecordingsBySetId[recording.loggedSetId] ?? []
        list.removeAll { $0.id == recording.id }
        list.append(recording)
        vbtRecordingsBySetId[recording.loggedSetId] = list
    }

    public func finishWorkout(completedAt: Date = Date()) async throws {
        guard let session else { return }
        try await workoutRepository.completeWorkoutSession(id: session.id, completedAt: completedAt)
        self.session?.completedAt = completedAt
        self.isFinished = true
    }

    public func displayUnit(for slot: ExerciseSlotKey, defaultUnit: WeightUnit) -> WeightUnit {
        displayUnitBySlot[slot] ?? defaultUnit
    }

    public func setDisplayUnit(_ unit: WeightUnit, for slot: ExerciseSlotKey) {
        displayUnitBySlot[slot] = unit
    }

    /// Returns the weight converted to `displayUnit` without mutating the underlying `LoggedSet`, preventing rounding drift.
    public func displayWeight(for set: LoggedSet, displayUnit: WeightUnit) -> Double? {
        guard let weight = set.weightValue else { return nil }
        if set.weightUnit == displayUnit {
            return weight
        }
        return WeightMath.fromKilograms(
            WeightMath.toKilograms(weight, unit: set.weightUnit),
            to: displayUnit
        )
    }

    public func previousReferenceText(for set: LoggedSet, displayUnit: WeightUnit? = nil) -> String? {
        guard let prevSets = previousSetsByExercise[set.exerciseId], !prevSets.isEmpty else {
            return nil
        }
        let matched = prevSets.first(where: { $0.setNumber == set.setNumber }) ?? prevSets.last
        guard let ref = matched else { return nil }

        var parts: [String] = []
        if let h = ref.heightValue, let hu = ref.heightUnit {
            parts.append("\(formatNumber(h)) \(hu.rawValue)")
        }
        if let w = ref.weightValue {
            let targetUnit = displayUnit ?? ref.weightUnit
            let displayedWeight: Double
            if ref.weightUnit == targetUnit {
                displayedWeight = w
            } else {
                displayedWeight = WeightMath.fromKilograms(WeightMath.toKilograms(w, unit: ref.weightUnit), to: targetUnit)
            }
            let suffix = ref.isPerHand ? "/hand" : ""
            parts.append("\(formatNumber(displayedWeight)) \(targetUnit.rawValue)\(suffix)")
        }
        if let r = ref.repsCompleted {
            let scope = ref.repsScope == .each ? " each" : ""
            parts.append("× \(r)\(scope)")
        } else if let d = ref.durationSeconds {
            parts.append("\(d)s")
        }
        if let rpe = ref.rpeActual {
            parts.append("@ RPE \(formatNumber(rpe))")
        }
        guard !parts.isEmpty else { return nil }

        let runLabel: String
        if let run = cycleRun, run.runNumber > 1 {
            runLabel = "Prev (C\(run.runNumber - 1))"
        } else {
            runLabel = "Prev"
        }
        return "\(runLabel): \(parts.joined(separator: " "))"
    }

    // MARK: - Private Helpers

    private func autoFillBackoffSets(from topSet: LoggedSet) async throws {
        let key = ExerciseSlotKey(blockLabel: topSet.blockLabel, exerciseId: topSet.exerciseId)
        guard let bundle = prescriptionsBySlot[key] else { return }

        for idx in loggedSets.indices {
            let candidate = loggedSets[idx]
            guard candidate.blockLabel == topSet.blockLabel,
                  candidate.exerciseId == topSet.exerciseId,
                  candidate.setNumber > topSet.setNumber,
                  !candidate.isCompleted,
                  let rx = bundle.sets.first(where: { $0.setNumber == candidate.setNumber }),
                  rx.loadPrescriptionType == .percentTopSet else {
                continue
            }

            if let suggested = BackoffCalculator.suggestedWeight(
                for: rx,
                topSetWeight: topSet.weightValue,
                topSetUnit: topSet.weightUnit,
                estimated1RMKg: nil,
                targetUnit: candidate.weightUnit
            ) {
                loggedSets[idx].weightValue = suggested
                try await workoutRepository.saveLoggedSet(loggedSets[idx])
            }
        }
    }

    private func formatNumber(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", value)
            : String(format: "%.1f", value)
    }
}
