import Foundation
import TrainingCore

// MARK: - Composite Read/Write Bundles

public struct FullSessionTemplate: Equatable, Hashable, Sendable {
    public let session: SessionTemplate
    public let blocks: [BlockWithExercises]

    public init(session: SessionTemplate, blocks: [BlockWithExercises]) {
        self.session = session
        self.blocks = blocks
    }
}

public struct FullCycleTemplate: Equatable, Hashable, Sendable {
    public let cycle: CycleTemplate
    public let sessions: [FullSessionTemplate]

    public init(cycle: CycleTemplate, sessions: [FullSessionTemplate]) {
        self.cycle = cycle
        self.sessions = sessions
    }
}

public struct WorkoutSessionDetail: Equatable, Hashable, Sendable {
    public let session: WorkoutSession
    public let loggedSets: [LoggedSet]

    public init(session: WorkoutSession, loggedSets: [LoggedSet]) {
        self.session = session
        self.loggedSets = loggedSets
    }
}

public struct ExerciseSessionHistory: Equatable, Hashable, Sendable {
    public let session: WorkoutSession
    public let runNumber: Int?
    public let sets: [LoggedSet]

    public init(session: WorkoutSession, runNumber: Int?, sets: [LoggedSet]) {
        self.session = session
        self.runNumber = runNumber
        self.sets = sets
    }
}

public struct VBTSetRecordingWithReps: Equatable, Hashable, Sendable {
    public let recording: VBTSetRecording
    public let reps: [VBTRep]

    public init(recording: VBTSetRecording, reps: [VBTRep]) {
        self.recording = recording
        self.reps = reps
    }
}

public enum RepositoryError: Error, Equatable, Sendable {
    case notFound(entity: String, id: UUID)
    case invalidOperation(String)
}

// MARK: - Repository Protocols

public protocol UserRepository: Sendable {
    func fetchDefaultUser() async throws -> UserProfile
    func save(_ user: UserProfile) async throws
}

public protocol ExerciseRepository: Sendable {
    func fetchAll(
        search: String?,
        category: ExerciseCategory?,
        equipment: EquipmentType?,
        vbtOnly: Bool
    ) async throws -> [Exercise]
    func save(_ exercise: Exercise) async throws
    func saveAll(_ exercises: [Exercise]) async throws
    func findByName(_ name: String) async throws -> Exercise?
}

public protocol ProgramRepository: Sendable {
    func fetchCycleTemplates() async throws -> [CycleTemplate]
    func fetchFullCycleTemplate(id: UUID) async throws -> FullCycleTemplate?
    func fetchStandaloneSessionTemplates() async throws -> [SessionTemplate]
    func fetchFullSessionTemplate(id: UUID) async throws -> FullSessionTemplate?
    func saveCycleTemplate(_ bundle: FullCycleTemplate) async throws
    func saveStandaloneSessionTemplate(_ bundle: FullSessionTemplate) async throws
    func duplicateWeek(cycleTemplateId: UUID, sourceWeek: Int, targetWeek: Int) async throws
}

public protocol WorkoutRepository: Sendable {
    func startCycleRun(cycleTemplateId: UUID, ownerUserId: UUID) async throws -> CycleRun
    func fetchActiveCycleRuns() async throws -> [CycleRun]
    func fetchSessions(cycleRunId: UUID) async throws -> [WorkoutSessionDetail]
    func startWorkoutSession(
        from sessionTemplateId: UUID?,
        cycleRunId: UUID?,
        ownerUserId: UUID,
        performedAt: Date,
        defaultUnit: WeightUnit
    ) async throws -> WorkoutSessionDetail
    func saveLoggedSet(_ set: LoggedSet) async throws
    func completeWorkoutSession(id: UUID, completedAt: Date) async throws
    func previousRunSets(
        cycleTemplateId: UUID?,
        weekNumber: Int?,
        dayNumber: Int?,
        exerciseId: UUID,
        beforeRunNumber: Int?
    ) async throws -> [LoggedSet]
    func fetchExerciseHistory(exerciseId: UUID) async throws -> [ExerciseSessionHistory]
}

public protocol VBTRecordingRepository: Sendable {
    func saveRecording(_ recording: VBTSetRecording, reps: [VBTRep]) async throws
    func toggleRepExcluded(repId: UUID, isExcluded: Bool) async throws -> VBTSetRecording
    func setKeepVideoForever(recordingId: UUID, keep: Bool) async throws
    func fetchRecordings(for loggedSetId: UUID) async throws -> [VBTSetRecordingWithReps]
    func fetchUnstarredRecordingsWithVideoOrderedOldestFirst() async throws -> [VBTSetRecording]
    func markVideoPruned(recordingId: UUID, prunedAt: Date) async throws
}
