import Foundation
import GRDB
import Testing
@testable import Persistence

@Test func initialMigrationCreatesAllThirteenTablesWithSyncColumns() throws {
    let appDB = try AppDatabase.makeEmptyInMemory()

    let tables = try appDB.dbWriter.read { db in
        try String.fetchAll(
            db,
            sql: """
            SELECT name FROM sqlite_master
            WHERE type = 'table'
              AND name NOT LIKE 'sqlite_%'
              AND name != 'grdb_migrations'
            """
        )
    }

    let expectedTables: Set<String> = [
        "users",
        "exercises",
        "programs",
        "cycle_templates",
        "session_templates",
        "block_templates",
        "exercise_prescriptions",
        "set_prescriptions",
        "cycle_runs",
        "workout_sessions",
        "logged_sets",
        "vbt_set_recordings",
        "vbt_reps"
    ]
    #expect(Set(tables) == expectedTables)

    // Every table must carry the 4 sync-ready columns.
    try appDB.dbWriter.read { db in
        for table in expectedTables {
            let columns = try Set(db.columns(in: table).map(\.name))
            #expect(columns.contains("id"), "Missing id in \(table)")
            #expect(columns.contains("created_at"), "Missing created_at in \(table)")
            #expect(columns.contains("updated_at"), "Missing updated_at in \(table)")
            #expect(columns.contains("deleted_at"), "Missing deleted_at in \(table)")
        }
    }
}

@Test func initialMigrationIncludesBoxJumpBackoffAndVBTColumns() throws {
    let appDB = try AppDatabase.makeEmptyInMemory()

    try appDB.dbWriter.read { db in
        let loggedSetCols = try Set(db.columns(in: "logged_sets").map(\.name))
        #expect(loggedSetCols.contains("height_value"))
        #expect(loggedSetCols.contains("height_unit"))
        #expect(loggedSetCols.contains("is_per_hand"))
        #expect(loggedSetCols.contains("reps_scope"))

        let setRxCols = try Set(db.columns(in: "set_prescriptions").map(\.name))
        #expect(setRxCols.contains("is_amrap"))
        #expect(setRxCols.contains("load_prescription_type"))
        #expect(setRxCols.contains("load_percentage"))
        #expect(setRxCols.contains("target_rpe"))

        let vbtCols = try Set(db.columns(in: "vbt_set_recordings").map(\.name))
        #expect(vbtCols.contains("limb_side"))
        #expect(vbtCols.contains("keep_video_forever"))
        #expect(vbtCols.contains("video_pruned_at"))
        #expect(vbtCols.contains("raw_trajectory_path"))
        #expect(vbtCols.contains("tripod_moved_warning"))
    }
}

@Test func initialMigrationCreatesRequiredIndexesAndEnforcesForeignKeys() throws {
    let appDB = try AppDatabase.makeEmptyInMemory()

    let indexes = try appDB.dbWriter.read { db in
        try String.fetchAll(
            db,
            sql: """
            SELECT name FROM sqlite_master
            WHERE type = 'index'
              AND name NOT LIKE 'sqlite_%'
            """
        )
    }

    let expectedIndexes: Set<String> = [
        "idx_session_templates_cycle_slot",
        "idx_logged_sets_session_exercise",
        "idx_vbt_recordings_set_side"
    ]
    #expect(expectedIndexes.isSubset(of: Set(indexes)))

    // Foreign key enforcement must reject a cycle_run pointing at a non-existent template/user.
    #expect(throws: DatabaseError.self) {
        try appDB.dbWriter.write { db in
            let now = "2026-12-17T00:00:00Z"
            try db.execute(
                sql: """
                INSERT INTO cycle_runs
                    (id, owner_user_id, cycle_template_id, run_number, started_at, status, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                arguments: [UUID().uuidString, UUID().uuidString, UUID().uuidString, 1, now, "active", now, now]
            )
        }
    }
}
