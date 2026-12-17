import Foundation
import GRDB
import TrainingCore

public struct SQLiteExerciseRepository: ExerciseRepository, Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func fetchAll(
        search: String? = nil,
        category: ExerciseCategory? = nil,
        equipment: EquipmentType? = nil,
        vbtOnly: Bool = false
    ) async throws -> [Exercise] {
        try await database.dbWriter.read { db in
            var request = ExerciseRecord.filter(Column("deleted_at") == nil)

            if let search, !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let pattern = "%\(search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())%"
                request = request.filter(sql: "LOWER(name) LIKE ?", arguments: [pattern])
            }
            if let category {
                request = request.filter(Column("category") == category.rawValue)
            }
            if let equipment {
                request = request.filter(Column("equipment_type") == equipment.rawValue)
            }
            if vbtOnly {
                request = request.filter(Column("default_vbt_mode") != VBTMode.none.rawValue)
            }

            let records = try request.order(Column("name").asc).fetchAll(db)
            return try records.map { try $0.toDomain() }
        }
    }

    public func save(_ exercise: Exercise) async throws {
        var updated = exercise
        updated.updatedAt = Date()
        let record = ExerciseRecord(from: updated)
        try await database.dbWriter.write { db in
            try record.save(db)
        }
    }

    public func saveAll(_ exercises: [Exercise]) async throws {
        guard !exercises.isEmpty else { return }
        let now = Date()
        let records = exercises.map { exercise -> ExerciseRecord in
            var updated = exercise
            updated.updatedAt = now
            return ExerciseRecord(from: updated)
        }
        try await database.dbWriter.write { db in
            for record in records {
                try record.save(db)
            }
        }
    }

    public func findByName(_ name: String) async throws -> Exercise? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return try await database.dbWriter.read { db in
            let record = try ExerciseRecord
                .filter(Column("deleted_at") == nil)
                .filter(sql: "LOWER(name) = ?", arguments: [trimmed])
                .fetchOne(db)
            return try record?.toDomain()
        }
    }
}
