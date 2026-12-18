import Foundation
import Observation
import Persistence
import TrainingCore
import VBTCamera

@MainActor
@Observable
public final class AppContainer {
    public let userRepository: any UserRepository
    public let exerciseRepository: any ExerciseRepository
    public let programRepository: any ProgramRepository
    public let workoutRepository: any WorkoutRepository
    public let vbtRecordingRepository: any VBTRecordingRepository
    public let clipStorageManager: ClipStorageManager
    public let vbtLauncher: any VBTLauncher

    public private(set) var currentUser: UserProfile?
    public private(set) var isBootstrapped: Bool = false
    public private(set) var bootstrapError: String?

    public init(
        database: AppDatabase,
        clipStorageManager: ClipStorageManager = ClipStorageManager.defaultDocumentsManager(),
        vbtLauncher: (any VBTLauncher)? = nil
    ) {
        let userRepo = SQLiteUserRepository(database: database)
        let vbtRepo = SQLiteVBTRecordingRepository(database: database)
        self.userRepository = userRepo
        self.exerciseRepository = SQLiteExerciseRepository(database: database)
        self.programRepository = SQLiteProgramRepository(database: database)
        self.workoutRepository = SQLiteWorkoutRepository(database: database)
        self.vbtRecordingRepository = vbtRepo
        self.clipStorageManager = clipStorageManager
        self.vbtLauncher = vbtLauncher ?? LiveVBTLauncher(
            vbtRecordingRepository: vbtRepo,
            userRepository: userRepo,
            clipStorageManager: clipStorageManager
        )
    }

    /// Opens the on-disk WAL SQLite database in Application Support/GymApp/gym.sqlite.
    public static func makeLive() throws -> AppContainer {
        let appSupport = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dbURL = appSupport
            .appendingPathComponent("GymApp", isDirectory: true)
            .appendingPathComponent("gym.sqlite")
        let database = try AppDatabase.openOnDisk(at: dbURL)
        return AppContainer(
            database: database,
            clipStorageManager: ClipStorageManager.defaultDocumentsManager()
        )
    }

    /// Creates an isolated in-memory container for SwiftUI Previews and unit tests.
    public static func makeInMemory() throws -> AppContainer {
        let database = try AppDatabase.makeEmptyInMemory()
        let tempClipsDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GymAppTests-Clips-\(UUID().uuidString)", isDirectory: true)
        return AppContainer(
            database: database,
            clipStorageManager: ClipStorageManager(rootDirectory: tempClipsDir)
        )
    }

    /// Ensures the default athlete profile exists, seeds the 141 bundled S&C exercises idempotently,
    /// and schedules background pruning of expired/over-cap unstarred video clips.
    public func bootstrap() async {
        guard !isBootstrapped else { return }
        do {
            let user = try await userRepository.fetchDefaultUser()
            _ = try await ExerciseSeeder.seedBundledExercisesIfNeeded(into: exerciseRepository)
            self.currentUser = user
            self.isBootstrapped = true
            self.bootstrapError = nil

            let storage = clipStorageManager
            let store = VBTRepositoryClipStoreAdapter(repository: vbtRecordingRepository)
            Task.detached(priority: .utility) {
                _ = try? await storage.pruneIfNeeded(
                    capMB: user.videoStorageCapMB,
                    maxAgeDays: user.videoRetentionDays,
                    store: store
                )
            }
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            self.bootstrapError = error.localizedDescription
        }
    }

    public func updateCurrentUser(_ updated: UserProfile) async throws {
        try await userRepository.save(updated)
        self.currentUser = updated
    }
}

extension Error {
    var isCancellation: Bool {
        if self is CancellationError { return true }
        if let urlError = self as? URLError, urlError.code == .cancelled { return true }
        let nsError = self as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }
}
