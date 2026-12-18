import Foundation
import Observation
import Persistence
import TrainingCore

public enum ProgramsError: LocalizedError, Equatable, Sendable {
    case emptyName
    case cycleNotFound

    public var errorDescription: String? {
        switch self {
        case .emptyName:
            return "Please enter a title."
        case .cycleNotFound:
            return "Could not load that cycle template."
        }
    }
}

@MainActor
@Observable
public final class ProgramsViewModel {
    private let programRepository: any ProgramRepository
    private let exerciseRepository: any ExerciseRepository
    private let workoutRepository: any WorkoutRepository
    private let ownerUserId: UUID

    public private(set) var cycles: [CycleTemplate] = []
    public private(set) var standaloneSessions: [SessionTemplate] = []
    public private(set) var activeRuns: [CycleRun] = []
    public private(set) var isLoading: Bool = false
    public var errorMessage: String?

    public init(
        programRepository: any ProgramRepository,
        exerciseRepository: any ExerciseRepository,
        workoutRepository: any WorkoutRepository,
        ownerUserId: UUID
    ) {
        self.programRepository = programRepository
        self.exerciseRepository = exerciseRepository
        self.workoutRepository = workoutRepository
        self.ownerUserId = ownerUserId
    }

    public func loadAll() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let loadedCycles = programRepository.fetchCycleTemplates()
            async let loadedStandalone = programRepository.fetchStandaloneSessionTemplates()
            async let loadedRuns = workoutRepository.fetchActiveCycleRuns()

            cycles = try await loadedCycles
            standaloneSessions = try await loadedStandalone
            activeRuns = try await loadedRuns
            errorMessage = nil
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    public func createCycle(
        name: String,
        weeksCount: Int = 3,
        daysPerWeek: Int = 3,
        notes: String? = nil
    ) async throws -> FullCycleTemplate {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProgramsError.emptyName }

        let safeWeeks = max(1, weeksCount)
        let safeDays = max(1, daysPerWeek)
        let now = Date()

        let cycle = CycleTemplate(
            ownerUserId: ownerUserId,
            programId: nil,
            name: trimmed,
            orderIndex: cycles.count,
            weeksCount: safeWeeks,
            daysPerWeek: safeDays,
            notes: notes?.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: now,
            updatedAt: now
        )

        // Seed Week 1 Day 1...daysPerWeek so the new cycle is immediately editable.
        let week1Sessions: [FullSessionTemplate] = (1...safeDays).map { day in
            let session = SessionTemplate(
                ownerUserId: ownerUserId,
                cycleTemplateId: cycle.id,
                weekNumber: 1,
                dayNumber: day,
                title: "Week 1 · Day \(day)",
                createdAt: now,
                updatedAt: now
            )
            return FullSessionTemplate(session: session, blocks: [])
        }

        let bundle = FullCycleTemplate(cycle: cycle, sessions: week1Sessions)
        try await programRepository.saveCycleTemplate(bundle)
        await loadAll()
        return bundle
    }

    @discardableResult
    public func createStandaloneSession(title: String, notes: String? = nil) async throws -> FullSessionTemplate {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProgramsError.emptyName }

        let now = Date()
        let session = SessionTemplate(
            ownerUserId: ownerUserId,
            cycleTemplateId: nil,
            weekNumber: nil,
            dayNumber: nil,
            title: trimmed,
            notes: notes?.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: now,
            updatedAt: now
        )
        let bundle = FullSessionTemplate(session: session, blocks: [])
        try await programRepository.saveStandaloneSessionTemplate(bundle)
        await loadAll()
        return bundle
    }

    public func loadFullCycle(id: UUID) async throws -> FullCycleTemplate? {
        try await programRepository.fetchFullCycleTemplate(id: id)
    }

    public func loadFullSession(id: UUID) async throws -> FullSessionTemplate? {
        try await programRepository.fetchFullSessionTemplate(id: id)
    }

    public func saveCycle(_ bundle: FullCycleTemplate) async throws {
        try await programRepository.saveCycleTemplate(bundle)
        await loadAll()
    }

    public func saveStandaloneSession(_ bundle: FullSessionTemplate) async throws {
        try await programRepository.saveStandaloneSessionTemplate(bundle)
        await loadAll()
    }

    public func duplicateWeek(cycleId: UUID, sourceWeek: Int, targetWeek: Int) async throws {
        try await programRepository.duplicateWeek(
            cycleTemplateId: cycleId,
            sourceWeek: sourceWeek,
            targetWeek: targetWeek
        )
        await loadAll()
    }

    @discardableResult
    public func startNewRun(cycleTemplateId: UUID) async throws -> CycleRun {
        let run = try await workoutRepository.startCycleRun(
            cycleTemplateId: cycleTemplateId,
            ownerUserId: ownerUserId
        )
        await loadAll()
        return run
    }

    @discardableResult
    public func importCycleJSON(_ data: Data) async throws -> CycleTemplate {
        let cycle = try await TemplateJSONCodec.importCycle(
            from: data,
            ownerUserId: ownerUserId,
            exerciseRepo: exerciseRepository,
            programRepo: programRepository
        )
        await loadAll()
        return cycle
    }

    @discardableResult
    public func importSampleGPPWeek1() async throws -> CycleTemplate {
        let data = try TemplateJSONCodec.loadBundledGPPWeek1Data()
        return try await importCycleJSON(data)
    }

    public func exportCycleJSON(cycleId: UUID) async throws -> Data {
        guard let full = try await programRepository.fetchFullCycleTemplate(id: cycleId) else {
            throw ProgramsError.cycleNotFound
        }
        return try TemplateJSONCodec.exportCycle(full)
    }

    // MARK: - Block Labelling Helpers

    /// Converts 0-based index to Excel-style lettered block labels: 0 -> "A", 7 -> "H", 26 -> "AA".
    public static func blockLabel(for index: Int) -> String {
        guard index >= 0 else { return "A" }
        var n = index
        var result = ""
        repeat {
            let scalar = UnicodeScalar(65 + (n % 26))!
            result = String(scalar) + result
            n = (n / 26) - 1
        } while n >= 0
        return result
    }

    public static func relabelBlocks(_ blocks: [BlockWithExercises]) -> [BlockWithExercises] {
        blocks.enumerated().map { idx, bundle in
            var block = bundle.block
            block.orderIndex = idx
            block.label = blockLabel(for: idx)
            return BlockWithExercises(block: block, exercises: bundle.exercises)
        }
    }
}
