import Foundation
import GRDB
import TrainingCore

public struct SQLiteUserRepository: UserRepository, Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func fetchDefaultUser() async throws -> UserProfile {
        try await database.dbWriter.write { db in
            if let existing = try UserRecord
                .filter(Column("deleted_at") == nil)
                .order(Column("created_at").asc)
                .fetchOne(db) {
                return try existing.toDomain()
            }
            let now = Date()
            let defaultUser = UserProfile(
                displayName: "Athlete",
                role: .athlete,
                preferredWeightUnit: .lb,
                createdAt: now,
                updatedAt: now
            )
            try UserRecord(from: defaultUser).insert(db)
            return defaultUser
        }
    }

    public func save(_ user: UserProfile) async throws {
        var updated = user
        updated.updatedAt = Date()
        let record = UserRecord(from: updated)
        try await database.dbWriter.write { db in
            try record.save(db)
        }
    }
}
