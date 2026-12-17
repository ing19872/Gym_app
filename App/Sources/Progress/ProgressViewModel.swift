import Foundation
import Observation
import Persistence
import TrainingCore

public struct ExerciseProgressPoint: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sessionDate: Date
    public let runNumber: Int?
    public let runLabel: String
    public let topWeightDisplay: Double
    public let estimated1RMDisplay: Double
    public let volumeDisplay: Double
    public let best2RMDisplay: Double?
    public let best3RMDisplay: Double?
    public let best5RMDisplay: Double?

    public init(
        id: UUID,
        sessionDate: Date,
        runNumber: Int?,
        runLabel: String,
        topWeightDisplay: Double,
        estimated1RMDisplay: Double,
        volumeDisplay: Double,
        best2RMDisplay: Double?,
        best3RMDisplay: Double?,
        best5RMDisplay: Double?
    ) {
        self.id = id
        self.sessionDate = sessionDate
        self.runNumber = runNumber
        self.runLabel = runLabel
        self.topWeightDisplay = topWeightDisplay
        self.estimated1RMDisplay = estimated1RMDisplay
        self.volumeDisplay = volumeDisplay
        self.best2RMDisplay = best2RMDisplay
        self.best3RMDisplay = best3RMDisplay
        self.best5RMDisplay = best5RMDisplay
    }
}

public struct ExercisePersonalRecords: Equatable, Sendable {
    public let heaviestLoadDisplay: Double?
    public let bestEstimated1RMDisplay: Double?
    public let best2RMDisplay: Double?
    public let best3RMDisplay: Double?
    public let best5RMDisplay: Double?
}

@MainActor
@Observable
public final class ProgressViewModel {
    private let workoutRepository: any WorkoutRepository
    private let programRepository: any ProgramRepository
    private let exerciseRepository: any ExerciseRepository

    public var displayUnit: WeightUnit
    public private(set) var activeRunSummaries: [CycleSummaryDTO] = []
    public private(set) var exercises: [Exercise] = []
    public private(set) var isLoading: Bool = false
    public var errorMessage: String?

    public init(
        workoutRepository: any WorkoutRepository,
        programRepository: any ProgramRepository,
        exerciseRepository: any ExerciseRepository,
        displayUnit: WeightUnit = .lb
    ) {
        self.workoutRepository = workoutRepository
        self.programRepository = programRepository
        self.exerciseRepository = exerciseRepository
        self.displayUnit = displayUnit
    }

    public func loadOverview() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let runs = workoutRepository.fetchActiveCycleRuns()
            async let cycles = programRepository.fetchCycleTemplates()
            async let allExercises = exerciseRepository.fetchAll(
                search: nil,
                category: nil,
                equipment: nil,
                vbtOnly: false
            )

            let loadedRuns = try await runs
            let loadedCycles = try await cycles
            let loadedExercises = try await allExercises

            let cycleById = Dictionary(uniqueKeysWithValues: loadedCycles.map { ($0.id, $0) })

            var summaries: [CycleSummaryDTO] = []
            for run in loadedRuns {
                let cycle = cycleById[run.cycleTemplateId]
                let planned = (cycle?.weeksCount ?? 3) * (cycle?.daysPerWeek ?? 3)
                let runSessions = try await workoutRepository.fetchSessions(cycleRunId: run.id)
                let completedCount = runSessions.filter { $0.session.completedAt != nil }.count
                let totalVolumeKg = runSessions.reduce(0.0) { partial, detail in
                    partial + RunComparisonEngine.sessionVolumeKg(sets: detail.loggedSets)
                }
                summaries.append(
                    CycleSummaryDTO(
                        cycleRunId: run.id,
                        cycleName: cycle?.name ?? "Training Cycle",
                        runNumber: run.runNumber,
                        completedSessions: completedCount,
                        plannedSessions: planned,
                        totalVolumeKg: totalVolumeKg
                    )
                )
            }

            activeRunSummaries = summaries
            exercises = loadedExercises
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func loadExerciseProgress(exerciseId: UUID) async throws -> [ExerciseProgressPoint] {
        let history = try await workoutRepository.fetchExerciseHistory(exerciseId: exerciseId)

        var points: [ExerciseProgressPoint] = []
        for entry in history {
            let completedSets = entry.sets.filter { $0.isCompleted }
            guard !completedSets.isEmpty else { continue }

            var topWeightKg = 0.0
            var bestE1RMKg = 0.0
            var best2RMKg: Double?
            var best3RMKg: Double?
            var best5RMKg: Double?

            for set in completedSets {
                guard let rawWeight = set.weightValue, rawWeight.isFinite, rawWeight > 0 else { continue }
                let kg = WeightMath.toKilograms(rawWeight, unit: set.weightUnit)
                if kg > topWeightKg { topWeightKg = kg }

                if let reps = set.repsCompleted, reps > 0 {
                    let e1rm = WeightMath.estimated1RM(weightKg: kg, reps: reps)
                    if e1rm > bestE1RMKg { bestE1RMKg = e1rm }
                    if reps >= 2 { best2RMKg = max(best2RMKg ?? 0, kg) }
                    if reps >= 3 { best3RMKg = max(best3RMKg ?? 0, kg) }
                    if reps >= 5 { best5RMKg = max(best5RMKg ?? 0, kg) }
                }
            }

            let volumeKg = RunComparisonEngine.sessionVolumeKg(sets: completedSets)
            let runLabel = entry.runNumber.map { "Cycle \($0)" } ?? "Freestyle"

            points.append(
                ExerciseProgressPoint(
                    id: entry.session.id,
                    sessionDate: entry.session.performedAt,
                    runNumber: entry.runNumber,
                    runLabel: runLabel,
                    topWeightDisplay: WeightMath.fromKilograms(topWeightKg, to: displayUnit),
                    estimated1RMDisplay: WeightMath.fromKilograms(bestE1RMKg, to: displayUnit),
                    volumeDisplay: WeightMath.fromKilograms(volumeKg, to: displayUnit),
                    best2RMDisplay: best2RMKg.map { WeightMath.fromKilograms($0, to: displayUnit) },
                    best3RMDisplay: best3RMKg.map { WeightMath.fromKilograms($0, to: displayUnit) },
                    best5RMDisplay: best5RMKg.map { WeightMath.fromKilograms($0, to: displayUnit) }
                )
            )
        }
        return points
    }

    public func computePersonalRecords(from points: [ExerciseProgressPoint]) -> ExercisePersonalRecords {
        ExercisePersonalRecords(
            heaviestLoadDisplay: points.map(\.topWeightDisplay).filter { $0 > 0 }.max(),
            bestEstimated1RMDisplay: points.map(\.estimated1RMDisplay).filter { $0 > 0 }.max(),
            best2RMDisplay: points.compactMap(\.best2RMDisplay).max(),
            best3RMDisplay: points.compactMap(\.best3RMDisplay).max(),
            best5RMDisplay: points.compactMap(\.best5RMDisplay).max()
        )
    }
}
