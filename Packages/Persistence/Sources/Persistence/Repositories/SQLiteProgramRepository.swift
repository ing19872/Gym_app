import Foundation
import GRDB
import TrainingCore

public struct SQLiteProgramRepository: ProgramRepository, Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func fetchCycleTemplates() async throws -> [CycleTemplate] {
        try await database.dbWriter.read { db in
            let records = try CycleTemplateRecord
                .filter(Column("deleted_at") == nil)
                .order(Column("order_index").asc, Column("name").asc)
                .fetchAll(db)
            return try records.map { try $0.toDomain() }
        }
    }

    public func fetchFullCycleTemplate(id: UUID) async throws -> FullCycleTemplate? {
        try await database.dbWriter.read { db in
            guard let cycleRecord = try CycleTemplateRecord
                .filter(Column("id") == id.uuidString)
                .filter(Column("deleted_at") == nil)
                .fetchOne(db) else {
                return nil
            }
            let cycle = try cycleRecord.toDomain()

            let sessionRecords = try SessionTemplateRecord
                .filter(Column("cycle_template_id") == id.uuidString)
                .filter(Column("deleted_at") == nil)
                .order(Column("week_number").asc, Column("day_number").asc)
                .fetchAll(db)

            var sessions: [FullSessionTemplate] = []
            for sRecord in sessionRecords {
                let sId = try ISO8601Codec.decodeUUID(sRecord.id, column: "id")
                if let full = try Self.loadFullSessionTemplate(db, id: sId) {
                    sessions.append(full)
                }
            }
            return FullCycleTemplate(cycle: cycle, sessions: sessions)
        }
    }

    public func fetchStandaloneSessionTemplates() async throws -> [SessionTemplate] {
        try await database.dbWriter.read { db in
            let records = try SessionTemplateRecord
                .filter(Column("deleted_at") == nil)
                .filter(Column("cycle_template_id") == nil)
                .order(Column("updated_at").desc)
                .fetchAll(db)
            return try records.map { try $0.toDomain() }
        }
    }

    public func fetchFullSessionTemplate(id: UUID) async throws -> FullSessionTemplate? {
        try await database.dbWriter.read { db in
            try Self.loadFullSessionTemplate(db, id: id)
        }
    }

    public func saveCycleTemplate(_ bundle: FullCycleTemplate) async throws {
        let now = Date()
        let nowString = ISO8601Codec.encode(now)

        try await database.dbWriter.write { db in
            var cycle = bundle.cycle
            cycle.updatedAt = now
            try CycleTemplateRecord(from: cycle).save(db)

            // Soft-delete any active sessions that were removed from this cycle.
            let incomingSessionIds = Set(bundle.sessions.map { $0.session.id.uuidString })
            let existingSessions = try SessionTemplateRecord
                .filter(Column("cycle_template_id") == cycle.id.uuidString)
                .filter(Column("deleted_at") == nil)
                .fetchAll(db)

            for existing in existingSessions where !incomingSessionIds.contains(existing.id) {
                try Self.softDeleteSessionTree(db, sessionId: existing.id, nowString: nowString)
            }

            for fullSession in bundle.sessions {
                try Self.saveFullSession(db, bundle: fullSession, now: now, nowString: nowString)
            }
        }
    }

    public func saveStandaloneSessionTemplate(_ bundle: FullSessionTemplate) async throws {
        let now = Date()
        let nowString = ISO8601Codec.encode(now)
        try await database.dbWriter.write { db in
            try Self.saveFullSession(db, bundle: bundle, now: now, nowString: nowString)
        }
    }

    public func duplicateWeek(cycleTemplateId: UUID, sourceWeek: Int, targetWeek: Int) async throws {
        guard sourceWeek != targetWeek else {
            throw RepositoryError.invalidOperation("Source and target week must differ.")
        }

        let now = Date()
        let nowString = ISO8601Codec.encode(now)

        try await database.dbWriter.write { db in
            guard var cycleRecord = try CycleTemplateRecord
                .filter(Column("id") == cycleTemplateId.uuidString)
                .filter(Column("deleted_at") == nil)
                .fetchOne(db) else {
                throw RepositoryError.notFound(entity: "CycleTemplate", id: cycleTemplateId)
            }

            // Soft-delete any existing active sessions in targetWeek so duplicating never creates duplicate days.
            let existingTargetSessions = try SessionTemplateRecord
                .filter(Column("cycle_template_id") == cycleTemplateId.uuidString)
                .filter(Column("week_number") == targetWeek)
                .filter(Column("deleted_at") == nil)
                .fetchAll(db)
            for existing in existingTargetSessions {
                try Self.softDeleteSessionTree(db, sessionId: existing.id, nowString: nowString)
            }

            let sourceSessions = try SessionTemplateRecord
                .filter(Column("deleted_at") == nil)
                .filter(Column("cycle_template_id") == cycleTemplateId.uuidString)
                .filter(Column("week_number") == sourceWeek)
                .order(Column("day_number").asc)
                .fetchAll(db)

            for sourceRecord in sourceSessions {
                let sourceId = try ISO8601Codec.decodeUUID(sourceRecord.id, column: "id")
                guard let fullSource = try Self.loadFullSessionTemplate(db, id: sourceId) else { continue }

                let clonedSession = SessionTemplate(
                    ownerUserId: fullSource.session.ownerUserId,
                    cycleTemplateId: cycleTemplateId,
                    weekNumber: targetWeek,
                    dayNumber: fullSource.session.dayNumber,
                    title: fullSource.session.title,
                    notes: fullSource.session.notes,
                    createdAt: now,
                    updatedAt: now
                )

                var clonedBlocks: [BlockWithExercises] = []
                for blockBundle in fullSource.blocks {
                    let clonedBlock = BlockTemplate(
                        sessionTemplateId: clonedSession.id,
                        label: blockBundle.block.label,
                        orderIndex: blockBundle.block.orderIndex,
                        blockType: blockBundle.block.blockType,
                        notes: blockBundle.block.notes,
                        createdAt: now,
                        updatedAt: now
                    )
                    var clonedExercises: [ExercisePrescriptionBundle] = []
                    for exBundle in blockBundle.exercises {
                        let clonedRx = ExercisePrescription(
                            blockTemplateId: clonedBlock.id,
                            exerciseId: exBundle.prescription.exerciseId,
                            orderIndex: exBundle.prescription.orderIndex,
                            tempo: exBundle.prescription.tempo,
                            cues: exBundle.prescription.cues,
                            restSeconds: exBundle.prescription.restSeconds,
                            createdAt: now,
                            updatedAt: now
                        )
                        let clonedSets = exBundle.sets.map { setRx in
                            SetPrescription(
                                exercisePrescriptionId: clonedRx.id,
                                setNumber: setRx.setNumber,
                                setRole: setRx.setRole,
                                targetReps: setRx.targetReps,
                                repsScope: setRx.repsScope,
                                isAmrap: setRx.isAmrap,
                                targetDurationMinSec: setRx.targetDurationMinSec,
                                targetDurationMaxSec: setRx.targetDurationMaxSec,
                                targetRpe: setRx.targetRpe,
                                loadPrescriptionType: setRx.loadPrescriptionType,
                                loadPercentage: setRx.loadPercentage,
                                loadHint: setRx.loadHint,
                                createdAt: now,
                                updatedAt: now
                            )
                        }
                        clonedExercises.append(
                            ExercisePrescriptionBundle(
                                prescription: clonedRx,
                                exercise: exBundle.exercise,
                                sets: clonedSets
                            )
                        )
                    }
                    clonedBlocks.append(BlockWithExercises(block: clonedBlock, exercises: clonedExercises))
                }

                try Self.saveFullSession(
                    db,
                    bundle: FullSessionTemplate(session: clonedSession, blocks: clonedBlocks),
                    now: now,
                    nowString: nowString
                )
            }

            if targetWeek > cycleRecord.weeksCount {
                cycleRecord.weeksCount = targetWeek
                cycleRecord.updatedAt = nowString
                try cycleRecord.update(db)
            }
        }
    }

    // MARK: - Internal Helpers (Shared with SQLiteWorkoutRepository)

    static func loadFullSessionTemplate(_ db: Database, id: UUID) throws -> FullSessionTemplate? {
        guard let sessionRecord = try SessionTemplateRecord
            .filter(Column("deleted_at") == nil)
            .filter(Column("id") == id.uuidString)
            .fetchOne(db) else {
            return nil
        }
        let session = try sessionRecord.toDomain()

        let blockRecords = try BlockTemplateRecord
            .filter(Column("deleted_at") == nil)
            .filter(Column("session_template_id") == id.uuidString)
            .order(Column("order_index").asc)
            .fetchAll(db)

        var blocks: [BlockWithExercises] = []
        for blockRecord in blockRecords {
            let block = try blockRecord.toDomain()
            let rxRecords = try ExercisePrescriptionRecord
                .filter(Column("deleted_at") == nil)
                .filter(Column("block_template_id") == block.id.uuidString)
                .order(Column("order_index").asc)
                .fetchAll(db)

            var exBundles: [ExercisePrescriptionBundle] = []
            for rxRecord in rxRecords {
                let rx = try rxRecord.toDomain()
                guard let exRecord = try ExerciseRecord.fetchOne(db, key: rx.exerciseId.uuidString) else {
                    throw RepositoryError.notFound(entity: "Exercise", id: rx.exerciseId)
                }
                let exercise = try exRecord.toDomain()
                let setRecords = try SetPrescriptionRecord
                    .filter(Column("deleted_at") == nil)
                    .filter(Column("exercise_prescription_id") == rx.id.uuidString)
                    .order(Column("set_number").asc)
                    .fetchAll(db)
                let sets = try setRecords.map { try $0.toDomain() }
                exBundles.append(ExercisePrescriptionBundle(prescription: rx, exercise: exercise, sets: sets))
            }
            blocks.append(BlockWithExercises(block: block, exercises: exBundles))
        }

        return FullSessionTemplate(session: session, blocks: blocks)
    }

    // MARK: - Private Soft-Delete & Upsert Helpers

    private static func saveFullSession(
        _ db: Database,
        bundle: FullSessionTemplate,
        now: Date,
        nowString: String
    ) throws {
        var session = bundle.session
        session.updatedAt = now
        try SessionTemplateRecord(from: session).save(db)

        let incomingBlockIds = Set(bundle.blocks.map { $0.block.id.uuidString })
        let existingBlocks = try BlockTemplateRecord
            .filter(Column("session_template_id") == session.id.uuidString)
            .filter(Column("deleted_at") == nil)
            .fetchAll(db)
        for existing in existingBlocks where !incomingBlockIds.contains(existing.id) {
            try softDeleteBlockTree(db, blockId: existing.id, nowString: nowString)
        }

        for blockBundle in bundle.blocks {
            var block = blockBundle.block
            block.updatedAt = now
            try BlockTemplateRecord(from: block).save(db)

            let incomingRxIds = Set(blockBundle.exercises.map { $0.prescription.id.uuidString })
            let existingRx = try ExercisePrescriptionRecord
                .filter(Column("block_template_id") == block.id.uuidString)
                .filter(Column("deleted_at") == nil)
                .fetchAll(db)
            for existing in existingRx where !incomingRxIds.contains(existing.id) {
                try softDeleteExerciseRxTree(db, exerciseRxId: existing.id, nowString: nowString)
            }

            for exBundle in blockBundle.exercises {
                var rx = exBundle.prescription
                rx.updatedAt = now
                try ExercisePrescriptionRecord(from: rx).save(db)

                let incomingSetIds = Set(exBundle.sets.map { $0.id.uuidString })
                let existingSets = try SetPrescriptionRecord
                    .filter(Column("exercise_prescription_id") == rx.id.uuidString)
                    .filter(Column("deleted_at") == nil)
                    .fetchAll(db)
                for var existing in existingSets where !incomingSetIds.contains(existing.id) {
                    existing.deletedAt = nowString
                    existing.updatedAt = nowString
                    try existing.update(db)
                }

                for var setRx in exBundle.sets {
                    setRx.updatedAt = now
                    try SetPrescriptionRecord(from: setRx).save(db)
                }
            }
        }
    }

    private static func softDeleteSessionTree(_ db: Database, sessionId: String, nowString: String) throws {
        let blocks = try BlockTemplateRecord
            .filter(Column("session_template_id") == sessionId)
            .filter(Column("deleted_at") == nil)
            .fetchAll(db)
        for block in blocks {
            try softDeleteBlockTree(db, blockId: block.id, nowString: nowString)
        }
        try db.execute(
            sql: "UPDATE session_templates SET deleted_at = ?, updated_at = ? WHERE id = ?",
            arguments: [nowString, nowString, sessionId]
        )
    }

    private static func softDeleteBlockTree(_ db: Database, blockId: String, nowString: String) throws {
        let rxRows = try ExercisePrescriptionRecord
            .filter(Column("block_template_id") == blockId)
            .filter(Column("deleted_at") == nil)
            .fetchAll(db)
        for rx in rxRows {
            try softDeleteExerciseRxTree(db, exerciseRxId: rx.id, nowString: nowString)
        }
        try db.execute(
            sql: "UPDATE block_templates SET deleted_at = ?, updated_at = ? WHERE id = ?",
            arguments: [nowString, nowString, blockId]
        )
    }

    private static func softDeleteExerciseRxTree(_ db: Database, exerciseRxId: String, nowString: String) throws {
        try db.execute(
            sql: "UPDATE set_prescriptions SET deleted_at = ?, updated_at = ? WHERE exercise_prescription_id = ? AND deleted_at IS NULL",
            arguments: [nowString, nowString, exerciseRxId]
        )
        try db.execute(
            sql: "UPDATE exercise_prescriptions SET deleted_at = ?, updated_at = ? WHERE id = ?",
            arguments: [nowString, nowString, exerciseRxId]
        )
    }
}
