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

public struct VelocityAtLoadPoint: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sessionDate: Date
    public let runNumber: Int?
    public let runLabel: String
    public let loadDisplay: Double
    public let meanVelocityMps: Double
    public let peakVelocityMps: Double?

    public init(
        id: UUID,
        sessionDate: Date,
        runNumber: Int?,
        runLabel: String,
        loadDisplay: Double,
        meanVelocityMps: Double,
        peakVelocityMps: Double?
    ) {
        self.id = id
        self.sessionDate = sessionDate
        self.runNumber = runNumber
        self.runLabel = runLabel
        self.loadDisplay = loadDisplay
        self.meanVelocityMps = meanVelocityMps
        self.peakVelocityMps = peakVelocityMps
    }
}

public struct UnilateralAsymmetryPoint: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sessionDate: Date
    public let runLabel: String
    public let leftVelocityMps: Double
    public let rightVelocityMps: Double
    public let asymmetryPct: Double

    public init(
        id: UUID,
        sessionDate: Date,
        runLabel: String,
        leftVelocityMps: Double,
        rightVelocityMps: Double,
        asymmetryPct: Double
    ) {
        self.id = id
        self.sessionDate = sessionDate
        self.runLabel = runLabel
        self.leftVelocityMps = leftVelocityMps
        self.rightVelocityMps = rightVelocityMps
        self.asymmetryPct = asymmetryPct
    }
}

public struct CompletedSessionSummary: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let cycleName: String
    public let runNumber: Int
    public let cycleRunId: UUID
    public let performedAt: Date
    public let completedAt: Date
    public let durationMinutes: Int?
    public let completedSetCount: Int
    public let totalVolumeKg: Double

    public init(
        id: UUID,
        title: String,
        cycleName: String,
        runNumber: Int,
        cycleRunId: UUID,
        performedAt: Date,
        completedAt: Date,
        durationMinutes: Int?,
        completedSetCount: Int,
        totalVolumeKg: Double
    ) {
        self.id = id
        self.title = title
        self.cycleName = cycleName
        self.runNumber = runNumber
        self.cycleRunId = cycleRunId
        self.performedAt = performedAt
        self.completedAt = completedAt
        self.durationMinutes = durationMinutes
        self.completedSetCount = completedSetCount
        self.totalVolumeKg = totalVolumeKg
    }
}

@MainActor
@Observable
public final class ProgressViewModel {
    private let workoutRepository: any WorkoutRepository
    private let programRepository: any ProgramRepository
    private let exerciseRepository: any ExerciseRepository
    private let vbtRecordingRepository: (any VBTRecordingRepository)?

    public var displayUnit: WeightUnit
    public private(set) var activeRunSummaries: [CycleSummaryDTO] = []
    public private(set) var completedSessions: [CompletedSessionSummary] = []
    public private(set) var exercises: [Exercise] = []
    public private(set) var isLoading: Bool = false
    public var errorMessage: String?

    public init(
        workoutRepository: any WorkoutRepository,
        programRepository: any ProgramRepository,
        exerciseRepository: any ExerciseRepository,
        vbtRecordingRepository: (any VBTRecordingRepository)? = nil,
        displayUnit: WeightUnit = .lb
    ) {
        self.workoutRepository = workoutRepository
        self.programRepository = programRepository
        self.exerciseRepository = exerciseRepository
        self.vbtRecordingRepository = vbtRecordingRepository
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
            var sessions: [CompletedSessionSummary] = []
            for run in loadedRuns {
                let cycle = cycleById[run.cycleTemplateId]
                let cycleName = cycle?.name ?? "Training Cycle"
                let planned = (cycle?.weeksCount ?? 3) * (cycle?.daysPerWeek ?? 3)
                let runSessions = try await workoutRepository.fetchSessions(cycleRunId: run.id)
                let completedCount = runSessions.filter { $0.session.completedAt != nil }.count
                let totalVolumeKg = runSessions.reduce(0.0) { partial, detail in
                    partial + RunComparisonEngine.sessionVolumeKg(sets: detail.loggedSets)
                }
                summaries.append(
                    CycleSummaryDTO(
                        cycleRunId: run.id,
                        cycleName: cycleName,
                        runNumber: run.runNumber,
                        completedSessions: completedCount,
                        plannedSessions: planned,
                        totalVolumeKg: totalVolumeKg
                    )
                )

                for detail in runSessions {
                    guard let completedAt = detail.session.completedAt else { continue }
                    let interval = completedAt.timeIntervalSince(detail.session.performedAt)
                    let durationMinutes: Int? = (interval > 0 && interval <= 6 * 3600)
                        ? max(1, Int((interval / 60.0).rounded()))
                        : nil
                    let completedSetCount = detail.loggedSets.filter(\.isCompleted).count
                    let volumeKg = RunComparisonEngine.sessionVolumeKg(sets: detail.loggedSets)
                    sessions.append(
                        CompletedSessionSummary(
                            id: detail.session.id,
                            title: detail.session.titleSnapshot,
                            cycleName: cycleName,
                            runNumber: run.runNumber,
                            cycleRunId: run.id,
                            performedAt: detail.session.performedAt,
                            completedAt: completedAt,
                            durationMinutes: durationMinutes,
                            completedSetCount: completedSetCount,
                            totalVolumeKg: volumeKg
                        )
                    )
                }
            }

            activeRunSummaries = summaries
            completedSessions = sessions.sorted { $0.performedAt > $1.performedAt }
            exercises = loadedExercises
            errorMessage = nil
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }

    public func loadPreviewData(
        activeRunSummaries: [CycleSummaryDTO],
        completedSessions: [CompletedSessionSummary],
        exercises: [Exercise]
    ) {
        self.activeRunSummaries = activeRunSummaries
        self.completedSessions = completedSessions.sorted { $0.performedAt > $1.performedAt }
        self.exercises = exercises
        self.errorMessage = nil
        self.isLoading = false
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

    /// Loads mean/peak velocity points for `exerciseId`, optionally filtered to a `targetLoadDisplay ± tolerancePct` band.
    public func loadVelocityAtLoad(
        exerciseId: UUID,
        targetLoadDisplay: Double? = nil,
        tolerancePct: Double = 5.0
    ) async throws -> [VelocityAtLoadPoint] {
        guard let vbtRepo = vbtRecordingRepository else { return [] }
        let history = try await workoutRepository.fetchExerciseHistory(exerciseId: exerciseId)

        var points: [VelocityAtLoadPoint] = []
        for entry in history {
            let runLabel = entry.runNumber.map { "Cycle \($0)" } ?? "Freestyle"
            for set in entry.sets where set.isCompleted {
                guard let rawWeight = set.weightValue, rawWeight.isFinite, rawWeight > 0 else { continue }
                let kg = WeightMath.toKilograms(rawWeight, unit: set.weightUnit)
                let loadDisplay = WeightMath.fromKilograms(kg, to: displayUnit)

                if let target = targetLoadDisplay, target > 0 {
                    let diffPct = abs(loadDisplay - target) / target * 100.0
                    if diffPct > tolerancePct { continue }
                }

                let recordings = try await vbtRepo.fetchRecordings(for: set.id)
                for bundle in recordings {
                    guard let meanVel = bundle.recording.meanVelocityMps, meanVel.isFinite, meanVel > 0 else { continue }
                    points.append(
                        VelocityAtLoadPoint(
                            id: bundle.recording.id,
                            sessionDate: entry.session.performedAt,
                            runNumber: entry.runNumber,
                            runLabel: runLabel,
                            loadDisplay: loadDisplay,
                            meanVelocityMps: meanVel,
                            peakVelocityMps: bundle.recording.peakVelocityMps
                        )
                    )
                }
            }
        }
        return points.sorted { $0.sessionDate < $1.sessionDate }
    }

    /// Pairs Left and Right recordings within the same session for unilateral exercises and computes % asymmetry.
    public func loadUnilateralAsymmetry(exerciseId: UUID) async throws -> [UnilateralAsymmetryPoint] {
        guard let vbtRepo = vbtRecordingRepository else { return [] }
        let history = try await workoutRepository.fetchExerciseHistory(exerciseId: exerciseId)

        var points: [UnilateralAsymmetryPoint] = []
        for entry in history {
            var leftVelocities: [Double] = []
            var rightVelocities: [Double] = []

            for set in entry.sets where set.isCompleted {
                let recordings = try await vbtRepo.fetchRecordings(for: set.id)
                for bundle in recordings {
                    guard let vel = bundle.recording.meanVelocityMps, vel.isFinite, vel > 0 else { continue }
                    switch bundle.recording.limbSide {
                    case .left: leftVelocities.append(vel)
                    case .right: rightVelocities.append(vel)
                    case .bilateral: break
                    }
                }
            }

            guard !leftVelocities.isEmpty, !rightVelocities.isEmpty else { continue }
            let leftMean = leftVelocities.reduce(0, +) / Double(leftVelocities.count)
            let rightMean = rightVelocities.reduce(0, +) / Double(rightVelocities.count)
            let maxSide = max(leftMean, rightMean)
            let asymmetryPct = maxSide > 0 ? abs(leftMean - rightMean) / maxSide * 100.0 : 0.0
            let runLabel = entry.runNumber.map { "Cycle \($0)" } ?? "Freestyle"

            points.append(
                UnilateralAsymmetryPoint(
                    id: entry.session.id,
                    sessionDate: entry.session.performedAt,
                    runLabel: runLabel,
                    leftVelocityMps: leftMean,
                    rightVelocityMps: rightMean,
                    asymmetryPct: asymmetryPct
                )
            )
        }
        return points.sorted { $0.sessionDate < $1.sessionDate }
    }
}
