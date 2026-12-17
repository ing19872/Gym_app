import Foundation
import Observation
import Persistence
import TrainingCore

@MainActor
@Observable
public final class AppContainer {
    public let userRepository: any UserRepository
    public let exerciseRepository: any ExerciseRepository
    public let programRepository: any ProgramRepository
    public let workoutRepository: any WorkoutRepository
    public let vbtRecordingRepository: any VBTRecordingRepository
    public let vbtLauncher: any VBTLauncher

    public private(set) var currentUser: UserProfile?
    public private(set) var isBootstrapped: Bool = false
    public private(set) var bootstrapError: String?

    public init(
        database: AppDatabase,
        vbtLauncher: any VBTLauncher = PlaceholderVBTLauncher()
    ) {
        self.userRepository = SQLiteUserRepository(database: database)
        self.exerciseRepository = SQLiteExerciseRepository(database: database)
        self.programRepository = SQLiteProgramRepository(database: database)
        self.workoutRepository = SQLiteWorkoutRepository(database: database)
        self.vbtRecordingRepository = SQLiteVBTRecordingRepository(database: database)
        self.vbtLauncher = vbtLauncher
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
        return AppContainer(database: database)
    }

    /// Creates an isolated in-memory container for SwiftUI Previews and unit tests.
    public static func makeInMemory() throws -> AppContainer {
        let database = try AppDatabase.makeEmptyInMemory()
        return AppContainer(database: database)
    }

    /// Ensures the default athlete profile exists and seeds the 141 bundled S&C exercises idempotently.
    public func bootstrap() async {
        guard !isBootstrapped else { return }
        do {
            let user = try await userRepository.fetchDefaultUser()
            _ = try await ExerciseSeeder.seedBundledExercisesIfNeeded(into: exerciseRepository)
            self.currentUser = user
            self.isBootstrapped = true
            self.bootstrapError = nil
        } catch {
            self.bootstrapError = error.localizedDescription
        }
    }

    public func updateCurrentUser(_ updated: UserProfile) async throws {
        try await userRepository.save(updated)
        self.currentUser = updated
    }
}
