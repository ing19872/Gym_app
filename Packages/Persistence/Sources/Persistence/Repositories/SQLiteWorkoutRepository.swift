import Foundation
import GRDB
import TrainingCore

public struct SQLiteWorkoutRepository: WorkoutRepository, Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func startCycleRun(cycleTemplateId: UUID, ownerUserId: UUID) async throws -> CycleRun {
        let now = Date()
        return try await database.dbWriter.write { db in
            let maxRun = try Int.fetchOne(
                db,
                sql: """
                SELECT COALESCE(MAX(run_number), 0)
                FROM cycle_runs
                WHERE cycle_template_id = ? AND deleted_at IS NULL
                """,
                arguments: [cycleTemplateId.uuidString]
            ) ?? 0

            let run = CycleRun(
                ownerUserId: ownerUserId,
                cycleTemplateId: cycleTemplateId,
                runNumber: maxRun + 1,
                startedAt: now,
                status: .active,
                createdAt: now,
                updatedAt: now
            )
            try CycleRunRecord(from: run).insert(db)
            return run
        }
    }

    public func fetchActiveCycleRuns() async throws -> [CycleRun] {
        try await database.dbWriter.read { db in
            let records = try CycleRunRecord
                .filter(Column("deleted_at") == nil)
                .filter(Column("status") == CycleRunStatus.active.rawValue)
                .order(Column("started_at").desc)
                .fetchAll(db)
            return try records.map { try $0.toDomain() }
        }
    }

    public func fetchSessions(cycleRunId: UUID) async throws -> [WorkoutSessionDetail] {
        try await database.dbWriter.read { db in
            let sessionRecords = try WorkoutSessionRecord
                .filter(Column("cycle_run_id") == cycleRunId.uuidString)
                .filter(Column("deleted_at") == nil)
                .order(Column("performed_at").asc)
                .fetchAll(db)

            var details: [WorkoutSessionDetail] = []
            for sRecord in sessionRecords {
                let setRecords = try LoggedSetRecord
                    .filter(Column("workout_session_id") == sRecord.id)
                    .filter(Column("deleted_at") == nil)
                    .order(Column("block_label").asc, Column("exercise_order").asc, Column("set_number").asc)
                    .fetchAll(db)
                details.append(
                    WorkoutSessionDetail(
                        session: try sRecord.toDomain(),
                        loggedSets: try setRecords.map { try $0.toDomain() }
                    )
                )
            }
            return details
        }
    }

    public func startWorkoutSession(
        from sessionTemplateId: UUID?,
        cycleRunId: UUID?,
        ownerUserId: UUID,
        performedAt: Date,
        defaultUnit: WeightUnit
    ) async throws -> WorkoutSessionDetail {
        try await database.dbWriter.write { db in
            if let sessionTemplateId {
                guard let fullTemplate = try SQLiteProgramRepository.loadFullSessionTemplate(db, id: sessionTemplateId) else {
                    throw RepositoryError.notFound(entity: "SessionTemplate", id: sessionTemplateId)
                }

                let (session, loggedSets) = SessionInstantiator.instantiate(
                    sessionTemplate: fullTemplate.session,
                    blocks: fullTemplate.blocks,
                    cycleRunId: cycleRunId,
                    ownerUserId: ownerUserId,
                    performedAt: performedAt,
                    defaultUnit: defaultUnit
                )
                try WorkoutSessionRecord(from: session).insert(db)
                for set in loggedSets {
                    try LoggedSetRecord(from: set).insert(db)
                }
                return WorkoutSessionDetail(session: session, loggedSets: loggedSets)
            } else {
                let now = Date()
                let session = WorkoutSession(
                    ownerUserId: ownerUserId,
                    cycleRunId: cycleRunId,
                    sessionTemplateId: nil,
                    weekNumber: nil,
                    dayNumber: nil,
                    titleSnapshot: "Freestyle Workout",
                    performedAt: performedAt,
                    createdAt: now,
                    updatedAt: now
                )
                try WorkoutSessionRecord(from: session).insert(db)
                return WorkoutSessionDetail(session: session, loggedSets: [])
            }
        }
    }

    public func saveLoggedSet(_ set: LoggedSet) async throws {
        var updated = set
        updated.updatedAt = Date()
        let record = LoggedSetRecord(from: updated)
        try await database.dbWriter.write { db in
            try record.save(db)
        }
    }

    public func completeWorkoutSession(id: UUID, completedAt: Date) async throws {
        let now = Date()
        try await database.dbWriter.write { db in
            guard var record = try WorkoutSessionRecord
                .filter(Column("id") == id.uuidString)
                .filter(Column("deleted_at") == nil)
                .fetchOne(db) else {
                throw RepositoryError.notFound(entity: "WorkoutSession", id: id)
            }
            record.completedAt = ISO8601Codec.encode(completedAt)
            record.updatedAt = ISO8601Codec.encode(now)
            try record.update(db)
        }
    }

    public func previousRunSets(
        cycleTemplateId: UUID?,
        weekNumber: Int?,
        dayNumber: Int?,
        exerciseId: UUID,
        beforeRunNumber: Int?
    ) async throws -> [LoggedSet] {
        try await database.dbWriter.read { db in
            var matchedSessionId: String?

            // 1. Primary lookup: same (cycle_template, week, day, exercise) from the most recent prior run with completed sets.
            if let cycleTemplateId, let weekNumber, let dayNumber, let beforeRunNumber {
                matchedSessionId = try String.fetchOne(
                    db,
                    sql: """
                    SELECT ws.id
                    FROM workout_sessions ws
                    JOIN cycle_runs cr ON cr.id = ws.cycle_run_id
                    WHERE cr.cycle_template_id = ?
                      AND ws.week_number = ?
                      AND ws.day_number = ?
                      AND cr.run_number < ?
                      AND ws.deleted_at IS NULL
                      AND cr.deleted_at IS NULL
                      AND EXISTS (
                          SELECT 1 FROM logged_sets ls
                          WHERE ls.workout_session_id = ws.id
                            AND ls.exercise_id = ?
                            AND ls.is_completed = 1
                            AND ls.deleted_at IS NULL
                      )
                    ORDER BY cr.run_number DESC, ws.performed_at DESC
                    LIMIT 1
                    """,
                    arguments: [
                        cycleTemplateId.uuidString,
                        weekNumber,
                        dayNumber,
                        beforeRunNumber,
                        exerciseId.uuidString
                    ]
                )
            }

            // 2. Fallback (Run #1 or standalone session): most recent completed session with completed sets for this exercise.
            if matchedSessionId == nil {
                matchedSessionId = try String.fetchOne(
                    db,
                    sql: """
                    SELECT ws.id
                    FROM workout_sessions ws
                    WHERE ws.completed_at IS NOT NULL
                      AND ws.deleted_at IS NULL
                      AND EXISTS (
                          SELECT 1 FROM logged_sets ls
                          WHERE ls.workout_session_id = ws.id
                            AND ls.exercise_id = ?
                            AND ls.is_completed = 1
                            AND ls.deleted_at IS NULL
                      )
                    ORDER BY ws.performed_at DESC
                    LIMIT 1
                    """,
                    arguments: [exerciseId.uuidString]
                )
            }

            guard let sessionId = matchedSessionId else {
                return []
            }

            let setRecords = try LoggedSetRecord
                .filter(Column("workout_session_id") == sessionId)
                .filter(Column("exercise_id") == exerciseId.uuidString)
                .filter(Column("is_completed") == true)
                .filter(Column("deleted_at") == nil)
                .order(Column("block_label").asc, Column("exercise_order").asc, Column("set_number").asc)
                .fetchAll(db)
            return try setRecords.map { try $0.toDomain() }
        }
    }

    public func fetchExerciseHistory(exerciseId: UUID) async throws -> [ExerciseSessionHistory] {
        try await database.dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT DISTINCT ws.*, cr.run_number AS joined_run_number
                FROM workout_sessions ws
                JOIN logged_sets ls ON ls.workout_session_id = ws.id
                LEFT JOIN cycle_runs cr ON cr.id = ws.cycle_run_id AND cr.deleted_at IS NULL
                WHERE ls.exercise_id = ?
                  AND ls.deleted_at IS NULL
                  AND ws.deleted_at IS NULL
                ORDER BY ws.performed_at ASC
                """,
                arguments: [exerciseId.uuidString]
            )

            var result: [ExerciseSessionHistory] = []
            for row in rows {
                let sessionRecord = try WorkoutSessionRecord(row: row)
                let session = try sessionRecord.toDomain()
                let runNumber: Int? = row["joined_run_number"]

                let setRecords = try LoggedSetRecord
                    .filter(Column("workout_session_id") == sessionRecord.id)
                    .filter(Column("exercise_id") == exerciseId.uuidString)
                    .filter(Column("deleted_at") == nil)
                    .order(Column("set_number").asc)
                    .fetchAll(db)
                let sets = try setRecords.map { try $0.toDomain() }
                result.append(ExerciseSessionHistory(session: session, runNumber: runNumber, sets: sets))
            }
            return result
        }
    }
}
