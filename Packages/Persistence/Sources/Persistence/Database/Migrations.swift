import GRDB

public enum DatabaseMigrations: Sendable {
    public static func register(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration("v1_initial") { db in
            // 1. Users
            try db.create(table: "users") { t in
                t.primaryKey("id", .text)
                t.column("display_name", .text).notNull()
                t.column("role", .text).notNull().defaults(to: "athlete")
                t.column("preferred_weight_unit", .text).notNull().defaults(to: "lb")
                t.column("height_cm", .double)
                t.column("video_storage_cap_mb", .integer).notNull().defaults(to: 5120)
                t.column("video_retention_days", .integer).notNull().defaults(to: 30)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 2. Exercises (owner_user_id is NULL for system-bundled exercises)
            try db.create(table: "exercises") { t in
                t.primaryKey("id", .text)
                t.column("owner_user_id", .text).references("users", onDelete: .setNull)
                t.column("name", .text).notNull()
                t.column("category", .text).notNull()
                t.column("equipment_type", .text).notNull()
                t.column("movement_pattern", .text).notNull()
                t.column("is_unilateral", .boolean).notNull().defaults(to: false)
                t.column("default_metric", .text).notNull().defaults(to: "reps")
                t.column("default_vbt_mode", .text).notNull().defaults(to: "none")
                t.column("vbt_profile", .text).notNull().defaults(to: "none")
                t.column("is_custom", .boolean).notNull().defaults(to: false)
                t.column("notes", .text)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 3. Programs (optional macrocycle container)
            try db.create(table: "programs") { t in
                t.primaryKey("id", .text)
                t.column("owner_user_id", .text).notNull().references("users", onDelete: .cascade)
                t.column("name", .text).notNull()
                t.column("description", .text)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 4. Cycle Templates (e.g. GPP 3-week block)
            try db.create(table: "cycle_templates") { t in
                t.primaryKey("id", .text)
                t.column("owner_user_id", .text).notNull().references("users", onDelete: .cascade)
                t.column("program_id", .text).references("programs", onDelete: .setNull)
                t.column("name", .text).notNull()
                t.column("order_index", .integer).notNull().defaults(to: 0)
                t.column("weeks_count", .integer).notNull().defaults(to: 3)
                t.column("days_per_week", .integer).notNull().defaults(to: 3)
                t.column("notes", .text)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 5. Session Templates (cycle_template_id is NULL for standalone custom sessions)
            try db.create(table: "session_templates") { t in
                t.primaryKey("id", .text)
                t.column("owner_user_id", .text).notNull().references("users", onDelete: .cascade)
                t.column("cycle_template_id", .text).references("cycle_templates", onDelete: .cascade)
                t.column("week_number", .integer)
                t.column("day_number", .integer)
                t.column("title", .text).notNull()
                t.column("notes", .text)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 6. Block Templates (lettered groups A, B, C...)
            try db.create(table: "block_templates") { t in
                t.primaryKey("id", .text)
                t.column("session_template_id", .text).notNull().references("session_templates", onDelete: .cascade)
                t.column("label", .text).notNull()
                t.column("order_index", .integer).notNull()
                t.column("block_type", .text).notNull().defaults(to: "straight")
                t.column("notes", .text)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 7. Exercise Prescriptions (ordered exercises inside a block)
            try db.create(table: "exercise_prescriptions") { t in
                t.primaryKey("id", .text)
                t.column("block_template_id", .text).notNull().references("block_templates", onDelete: .cascade)
                t.column("exercise_id", .text).notNull().references("exercises", onDelete: .restrict)
                t.column("order_index", .integer).notNull()
                t.column("tempo", .text)
                t.column("cues", .text)
                t.column("rest_seconds", .integer)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 8. Set Prescriptions (per-set targets, RPE, top-set RM & back-off %)
            try db.create(table: "set_prescriptions") { t in
                t.primaryKey("id", .text)
                t.column("exercise_prescription_id", .text).notNull().references("exercise_prescriptions", onDelete: .cascade)
                t.column("set_number", .integer).notNull()
                t.column("set_role", .text).notNull().defaults(to: "working")
                t.column("target_reps", .integer)
                t.column("reps_scope", .text).notNull().defaults(to: "total")
                t.column("is_amrap", .boolean).notNull().defaults(to: false)
                t.column("target_duration_min_sec", .integer)
                t.column("target_duration_max_sec", .integer)
                t.column("target_rpe", .double)
                t.column("load_prescription_type", .text).notNull().defaults(to: "manual")
                t.column("load_percentage", .double)
                t.column("load_hint", .text)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 9. Cycle Runs (immutable execution instances: Run #1, Run #2...)
            try db.create(table: "cycle_runs") { t in
                t.primaryKey("id", .text)
                t.column("owner_user_id", .text).notNull().references("users", onDelete: .cascade)
                t.column("cycle_template_id", .text).notNull().references("cycle_templates", onDelete: .restrict)
                t.column("run_number", .integer).notNull()
                t.column("started_at", .text).notNull()
                t.column("completed_at", .text)
                t.column("status", .text).notNull().defaults(to: "active")
                t.column("notes", .text)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 10. Workout Sessions (onDelete: .setNull keeps history even if a template is removed)
            try db.create(table: "workout_sessions") { t in
                t.primaryKey("id", .text)
                t.column("owner_user_id", .text).notNull().references("users", onDelete: .cascade)
                t.column("cycle_run_id", .text).references("cycle_runs", onDelete: .setNull)
                t.column("session_template_id", .text).references("session_templates", onDelete: .setNull)
                t.column("week_number", .integer)
                t.column("day_number", .integer)
                t.column("title_snapshot", .text).notNull()
                t.column("performed_at", .text).notNull()
                t.column("completed_at", .text)
                t.column("notes", .text)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 11. Logged Sets (snapshots set metadata so template edits never mutate history)
            try db.create(table: "logged_sets") { t in
                t.primaryKey("id", .text)
                t.column("workout_session_id", .text).notNull().references("workout_sessions", onDelete: .cascade)
                t.column("exercise_id", .text).notNull().references("exercises", onDelete: .restrict)
                t.column("block_label", .text).notNull()
                t.column("exercise_order", .integer).notNull()
                t.column("set_number", .integer).notNull()
                t.column("set_role", .text).notNull().defaults(to: "working")
                t.column("weight_value", .double)
                t.column("weight_unit", .text).notNull().defaults(to: "lb")
                t.column("is_per_hand", .boolean).notNull().defaults(to: false)
                t.column("reps_completed", .integer)
                t.column("reps_scope", .text).notNull().defaults(to: "total")
                t.column("duration_seconds", .integer)
                t.column("height_value", .double)
                t.column("height_unit", .text)
                t.column("rpe_actual", .double)
                t.column("is_completed", .boolean).notNull().defaults(to: false)
                t.column("notes", .text)
                t.column("completed_at", .text)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 12. VBT Set Recordings (0..N per logged_set for bilateral or separate left/right takes)
            try db.create(table: "vbt_set_recordings") { t in
                t.primaryKey("id", .text)
                t.column("logged_set_id", .text).notNull().references("logged_sets", onDelete: .cascade)
                t.column("limb_side", .text).notNull().defaults(to: "bilateral")
                t.column("tracking_mode", .text).notNull()
                t.column("vbt_profile", .text).notNull()
                t.column("calibration_method", .text).notNull()
                t.column("calibration_value_mm", .double)
                t.column("fps", .integer).notNull().defaults(to: 60)
                t.column("video_local_path", .text)
                t.column("video_pruned_at", .text)
                t.column("keep_video_forever", .boolean).notNull().defaults(to: false)
                t.column("raw_trajectory_path", .text)
                t.column("mean_velocity_mps", .double)
                t.column("peak_velocity_mps", .double)
                t.column("velocity_loss_pct", .double)
                t.column("mean_rom_cm", .double)
                t.column("tripod_moved_warning", .boolean).notNull().defaults(to: false)
                t.column("tracking_status", .text).notNull().defaults(to: "ok")
                t.column("device_model", .text).notNull()
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // 13. VBT Reps (per-rep velocities, ROM, and downsampled bar path)
            try db.create(table: "vbt_reps") { t in
                t.primaryKey("id", .text)
                t.column("vbt_set_recording_id", .text).notNull().references("vbt_set_recordings", onDelete: .cascade)
                t.column("rep_number", .integer).notNull()
                t.column("start_timestamp_sec", .double).notNull()
                t.column("peak_timestamp_sec", .double).notNull()
                t.column("end_timestamp_sec", .double).notNull()
                t.column("mean_velocity_mps", .double).notNull()
                t.column("peak_velocity_mps", .double).notNull()
                t.column("rom_cm", .double).notNull()
                t.column("concentric_duration_ms", .integer).notNull()
                t.column("eccentric_duration_ms", .integer).notNull()
                t.column("bar_path_json", .text).notNull().defaults(to: "[]")
                t.column("is_excluded", .boolean).notNull().defaults(to: false)
                t.column("created_at", .text).notNull()
                t.column("updated_at", .text).notNull()
                t.column("deleted_at", .text)
            }

            // Indexes for fast run-matching, session logging, and unilateral VBT lookups
            try db.create(
                index: "idx_session_templates_cycle_slot",
                on: "session_templates",
                columns: ["cycle_template_id", "week_number", "day_number"]
            )
            try db.create(
                index: "idx_logged_sets_session_exercise",
                on: "logged_sets",
                columns: ["workout_session_id", "exercise_id"]
            )
            try db.create(
                index: "idx_vbt_recordings_set_side",
                on: "vbt_set_recordings",
                columns: ["logged_set_id", "limb_side"]
            )
        }

        migrator.registerMigration("v2_video_url") { db in
            try db.alter(table: "exercises") { t in
                t.add(column: "video_url", .text)
            }
            try db.alter(table: "exercise_prescriptions") { t in
                t.add(column: "video_url", .text)
            }
        }

        migrator.registerMigration("v3_jump_height_metrics") { db in
            try db.alter(table: "vbt_reps") { t in
                t.add(column: "flight_time_ms", .double)
                t.add(column: "jump_height_cm", .double)
                t.add(column: "ground_contact_time_ms", .double)
            }
        }
    }
}
