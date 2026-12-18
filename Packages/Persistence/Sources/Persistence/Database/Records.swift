import Foundation
import GRDB
import TrainingCore

public enum PersistenceRecordError: Error, Equatable, Sendable {
    case invalidUUID(column: String, value: String)
    case invalidDate(column: String, value: String)
    case invalidEnum(column: String, value: String)
    case invalidJSON(column: String)
}

enum ISO8601Codec: Sendable {
    static func encode(_ date: Date) -> String {
        date.ISO8601Format(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    static func encode(_ date: Date?) -> String? {
        date.map { encode($0) }
    }

    static func decode(_ string: String, column: String) throws -> Date {
        let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        if let date = try? fractionalStyle.parse(string) {
            return date
        }
        let wholeSecondStyle = Date.ISO8601FormatStyle()
        if let date = try? wholeSecondStyle.parse(string) {
            return date
        }
        throw PersistenceRecordError.invalidDate(column: column, value: string)
    }

    static func decodeOptional(_ string: String?, column: String) throws -> Date? {
        guard let string else { return nil }
        return try decode(string, column: column)
    }

    static func decodeUUID(_ string: String, column: String) throws -> UUID {
        guard let uuid = UUID(uuidString: string) else {
            throw PersistenceRecordError.invalidUUID(column: column, value: string)
        }
        return uuid
    }

    static func decodeOptionalUUID(_ string: String?, column: String) throws -> UUID? {
        guard let string else { return nil }
        return try decodeUUID(string, column: column)
    }

    static func decodeEnum<T: RawRepresentable>(_ raw: String, column: String) throws -> T where T.RawValue == String {
        guard let value = T(rawValue: raw) else {
            throw PersistenceRecordError.invalidEnum(column: column, value: raw)
        }
        return value
    }

    static func decodeOptionalEnum<T: RawRepresentable>(_ raw: String?, column: String) throws -> T? where T.RawValue == String {
        guard let raw else { return nil }
        return try decodeEnum(raw, column: column)
    }
}

// MARK: - 1. UserRecord

public struct UserRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "users"

    public var id: String
    public var displayName: String
    public var role: String
    public var preferredWeightUnit: String
    public var heightCm: Double?
    public var videoStorageCapMB: Int
    public var videoRetentionDays: Int
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case role
        case preferredWeightUnit = "preferred_weight_unit"
        case heightCm = "height_cm"
        case videoStorageCapMB = "video_storage_cap_mb"
        case videoRetentionDays = "video_retention_days"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: UserProfile) {
        self.id = domain.id.uuidString
        self.displayName = domain.displayName
        self.role = domain.role.rawValue
        self.preferredWeightUnit = domain.preferredWeightUnit.rawValue
        self.heightCm = domain.heightCm
        self.videoStorageCapMB = domain.videoStorageCapMB
        self.videoRetentionDays = domain.videoRetentionDays
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> UserProfile {
        UserProfile(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            displayName: displayName,
            role: try ISO8601Codec.decodeEnum(role, column: "role"),
            preferredWeightUnit: try ISO8601Codec.decodeEnum(preferredWeightUnit, column: "preferred_weight_unit"),
            heightCm: heightCm,
            videoStorageCapMB: videoStorageCapMB,
            videoRetentionDays: videoRetentionDays,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 2. ExerciseRecord

public struct ExerciseRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "exercises"

    public var id: String
    public var ownerUserId: String?
    public var name: String
    public var category: String
    public var equipmentType: String
    public var movementPattern: String
    public var isUnilateral: Bool
    public var defaultMetric: String
    public var defaultVbtMode: String
    public var vbtProfile: String
    public var isCustom: Bool
    public var notes: String?
    public var videoURL: String?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case ownerUserId = "owner_user_id"
        case name
        case category
        case equipmentType = "equipment_type"
        case movementPattern = "movement_pattern"
        case isUnilateral = "is_unilateral"
        case defaultMetric = "default_metric"
        case defaultVbtMode = "default_vbt_mode"
        case vbtProfile = "vbt_profile"
        case isCustom = "is_custom"
        case notes
        case videoURL = "video_url"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: Exercise) {
        self.id = domain.id.uuidString
        self.ownerUserId = domain.ownerUserId?.uuidString
        self.name = domain.name
        self.category = domain.category.rawValue
        self.equipmentType = domain.equipmentType.rawValue
        self.movementPattern = domain.movementPattern.rawValue
        self.isUnilateral = domain.isUnilateral
        self.defaultMetric = domain.defaultMetric.rawValue
        self.defaultVbtMode = domain.defaultVbtMode.rawValue
        self.vbtProfile = domain.vbtProfile.rawValue
        self.isCustom = domain.isCustom
        self.notes = domain.notes
        self.videoURL = domain.videoURL
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> Exercise {
        Exercise(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            ownerUserId: try ISO8601Codec.decodeOptionalUUID(ownerUserId, column: "owner_user_id"),
            name: name,
            category: try ISO8601Codec.decodeEnum(category, column: "category"),
            equipmentType: try ISO8601Codec.decodeEnum(equipmentType, column: "equipment_type"),
            movementPattern: try ISO8601Codec.decodeEnum(movementPattern, column: "movement_pattern"),
            isUnilateral: isUnilateral,
            defaultMetric: try ISO8601Codec.decodeEnum(defaultMetric, column: "default_metric"),
            defaultVbtMode: try ISO8601Codec.decodeEnum(defaultVbtMode, column: "default_vbt_mode"),
            vbtProfile: try ISO8601Codec.decodeEnum(vbtProfile, column: "vbt_profile"),
            isCustom: isCustom,
            notes: notes,
            videoURL: videoURL,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 3. ProgramRecord

public struct ProgramRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "programs"

    public var id: String
    public var ownerUserId: String
    public var name: String
    public var description: String?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case ownerUserId = "owner_user_id"
        case name
        case description
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: Program) {
        self.id = domain.id.uuidString
        self.ownerUserId = domain.ownerUserId.uuidString
        self.name = domain.name
        self.description = domain.description
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> Program {
        Program(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            ownerUserId: try ISO8601Codec.decodeUUID(ownerUserId, column: "owner_user_id"),
            name: name,
            description: description,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 4. CycleTemplateRecord

public struct CycleTemplateRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "cycle_templates"

    public var id: String
    public var ownerUserId: String
    public var programId: String?
    public var name: String
    public var orderIndex: Int
    public var weeksCount: Int
    public var daysPerWeek: Int
    public var notes: String?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case ownerUserId = "owner_user_id"
        case programId = "program_id"
        case name
        case orderIndex = "order_index"
        case weeksCount = "weeks_count"
        case daysPerWeek = "days_per_week"
        case notes
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: CycleTemplate) {
        self.id = domain.id.uuidString
        self.ownerUserId = domain.ownerUserId.uuidString
        self.programId = domain.programId?.uuidString
        self.name = domain.name
        self.orderIndex = domain.orderIndex
        self.weeksCount = domain.weeksCount
        self.daysPerWeek = domain.daysPerWeek
        self.notes = domain.notes
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> CycleTemplate {
        CycleTemplate(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            ownerUserId: try ISO8601Codec.decodeUUID(ownerUserId, column: "owner_user_id"),
            programId: try ISO8601Codec.decodeOptionalUUID(programId, column: "program_id"),
            name: name,
            orderIndex: orderIndex,
            weeksCount: weeksCount,
            daysPerWeek: daysPerWeek,
            notes: notes,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 5. SessionTemplateRecord

public struct SessionTemplateRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "session_templates"

    public var id: String
    public var ownerUserId: String
    public var cycleTemplateId: String?
    public var weekNumber: Int?
    public var dayNumber: Int?
    public var title: String
    public var notes: String?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case ownerUserId = "owner_user_id"
        case cycleTemplateId = "cycle_template_id"
        case weekNumber = "week_number"
        case dayNumber = "day_number"
        case title
        case notes
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: SessionTemplate) {
        self.id = domain.id.uuidString
        self.ownerUserId = domain.ownerUserId.uuidString
        self.cycleTemplateId = domain.cycleTemplateId?.uuidString
        self.weekNumber = domain.weekNumber
        self.dayNumber = domain.dayNumber
        self.title = domain.title
        self.notes = domain.notes
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> SessionTemplate {
        SessionTemplate(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            ownerUserId: try ISO8601Codec.decodeUUID(ownerUserId, column: "owner_user_id"),
            cycleTemplateId: try ISO8601Codec.decodeOptionalUUID(cycleTemplateId, column: "cycle_template_id"),
            weekNumber: weekNumber,
            dayNumber: dayNumber,
            title: title,
            notes: notes,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 6. BlockTemplateRecord

public struct BlockTemplateRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "block_templates"

    public var id: String
    public var sessionTemplateId: String
    public var label: String
    public var orderIndex: Int
    public var blockType: String
    public var notes: String?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case sessionTemplateId = "session_template_id"
        case label
        case orderIndex = "order_index"
        case blockType = "block_type"
        case notes
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: BlockTemplate) {
        self.id = domain.id.uuidString
        self.sessionTemplateId = domain.sessionTemplateId.uuidString
        self.label = domain.label
        self.orderIndex = domain.orderIndex
        self.blockType = domain.blockType.rawValue
        self.notes = domain.notes
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> BlockTemplate {
        BlockTemplate(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            sessionTemplateId: try ISO8601Codec.decodeUUID(sessionTemplateId, column: "session_template_id"),
            label: label,
            orderIndex: orderIndex,
            blockType: try ISO8601Codec.decodeEnum(blockType, column: "block_type"),
            notes: notes,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 7. ExercisePrescriptionRecord

public struct ExercisePrescriptionRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "exercise_prescriptions"

    public var id: String
    public var blockTemplateId: String
    public var exerciseId: String
    public var orderIndex: Int
    public var tempo: String?
    public var cues: String?
    public var restSeconds: Int?
    public var videoURL: String?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case blockTemplateId = "block_template_id"
        case exerciseId = "exercise_id"
        case orderIndex = "order_index"
        case tempo
        case cues
        case restSeconds = "rest_seconds"
        case videoURL = "video_url"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: ExercisePrescription) {
        self.id = domain.id.uuidString
        self.blockTemplateId = domain.blockTemplateId.uuidString
        self.exerciseId = domain.exerciseId.uuidString
        self.orderIndex = domain.orderIndex
        self.tempo = domain.tempo
        self.cues = domain.cues
        self.restSeconds = domain.restSeconds
        self.videoURL = domain.videoURL
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> ExercisePrescription {
        ExercisePrescription(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            blockTemplateId: try ISO8601Codec.decodeUUID(blockTemplateId, column: "block_template_id"),
            exerciseId: try ISO8601Codec.decodeUUID(exerciseId, column: "exercise_id"),
            orderIndex: orderIndex,
            tempo: tempo,
            cues: cues,
            restSeconds: restSeconds,
            videoURL: videoURL,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 8. SetPrescriptionRecord

public struct SetPrescriptionRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "set_prescriptions"

    public var id: String
    public var exercisePrescriptionId: String
    public var setNumber: Int
    public var setRole: String
    public var targetReps: Int?
    public var repsScope: String
    public var isAmrap: Bool
    public var targetDurationMinSec: Int?
    public var targetDurationMaxSec: Int?
    public var targetRpe: Double?
    public var loadPrescriptionType: String
    public var loadPercentage: Double?
    public var loadHint: String?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case exercisePrescriptionId = "exercise_prescription_id"
        case setNumber = "set_number"
        case setRole = "set_role"
        case targetReps = "target_reps"
        case repsScope = "reps_scope"
        case isAmrap = "is_amrap"
        case targetDurationMinSec = "target_duration_min_sec"
        case targetDurationMaxSec = "target_duration_max_sec"
        case targetRpe = "target_rpe"
        case loadPrescriptionType = "load_prescription_type"
        case loadPercentage = "load_percentage"
        case loadHint = "load_hint"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: SetPrescription) {
        self.id = domain.id.uuidString
        self.exercisePrescriptionId = domain.exercisePrescriptionId.uuidString
        self.setNumber = domain.setNumber
        self.setRole = domain.setRole.rawValue
        self.targetReps = domain.targetReps
        self.repsScope = domain.repsScope.rawValue
        self.isAmrap = domain.isAmrap
        self.targetDurationMinSec = domain.targetDurationMinSec
        self.targetDurationMaxSec = domain.targetDurationMaxSec
        self.targetRpe = domain.targetRpe
        self.loadPrescriptionType = domain.loadPrescriptionType.rawValue
        self.loadPercentage = domain.loadPercentage
        self.loadHint = domain.loadHint
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> SetPrescription {
        SetPrescription(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            exercisePrescriptionId: try ISO8601Codec.decodeUUID(exercisePrescriptionId, column: "exercise_prescription_id"),
            setNumber: setNumber,
            setRole: try ISO8601Codec.decodeEnum(setRole, column: "set_role"),
            targetReps: targetReps,
            repsScope: try ISO8601Codec.decodeEnum(repsScope, column: "reps_scope"),
            isAmrap: isAmrap,
            targetDurationMinSec: targetDurationMinSec,
            targetDurationMaxSec: targetDurationMaxSec,
            targetRpe: targetRpe,
            loadPrescriptionType: try ISO8601Codec.decodeEnum(loadPrescriptionType, column: "load_prescription_type"),
            loadPercentage: loadPercentage,
            loadHint: loadHint,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 9. CycleRunRecord

public struct CycleRunRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "cycle_runs"

    public var id: String
    public var ownerUserId: String
    public var cycleTemplateId: String
    public var runNumber: Int
    public var startedAt: String
    public var completedAt: String?
    public var status: String
    public var notes: String?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case ownerUserId = "owner_user_id"
        case cycleTemplateId = "cycle_template_id"
        case runNumber = "run_number"
        case startedAt = "started_at"
        case completedAt = "completed_at"
        case status
        case notes
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: CycleRun) {
        self.id = domain.id.uuidString
        self.ownerUserId = domain.ownerUserId.uuidString
        self.cycleTemplateId = domain.cycleTemplateId.uuidString
        self.runNumber = domain.runNumber
        self.startedAt = ISO8601Codec.encode(domain.startedAt)
        self.completedAt = ISO8601Codec.encode(domain.completedAt)
        self.status = domain.status.rawValue
        self.notes = domain.notes
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> CycleRun {
        CycleRun(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            ownerUserId: try ISO8601Codec.decodeUUID(ownerUserId, column: "owner_user_id"),
            cycleTemplateId: try ISO8601Codec.decodeUUID(cycleTemplateId, column: "cycle_template_id"),
            runNumber: runNumber,
            startedAt: try ISO8601Codec.decode(startedAt, column: "started_at"),
            completedAt: try ISO8601Codec.decodeOptional(completedAt, column: "completed_at"),
            status: try ISO8601Codec.decodeEnum(status, column: "status"),
            notes: notes,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 10. WorkoutSessionRecord

public struct WorkoutSessionRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "workout_sessions"

    public var id: String
    public var ownerUserId: String
    public var cycleRunId: String?
    public var sessionTemplateId: String?
    public var weekNumber: Int?
    public var dayNumber: Int?
    public var titleSnapshot: String
    public var performedAt: String
    public var completedAt: String?
    public var notes: String?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case ownerUserId = "owner_user_id"
        case cycleRunId = "cycle_run_id"
        case sessionTemplateId = "session_template_id"
        case weekNumber = "week_number"
        case dayNumber = "day_number"
        case titleSnapshot = "title_snapshot"
        case performedAt = "performed_at"
        case completedAt = "completed_at"
        case notes
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: WorkoutSession) {
        self.id = domain.id.uuidString
        self.ownerUserId = domain.ownerUserId.uuidString
        self.cycleRunId = domain.cycleRunId?.uuidString
        self.sessionTemplateId = domain.sessionTemplateId?.uuidString
        self.weekNumber = domain.weekNumber
        self.dayNumber = domain.dayNumber
        self.titleSnapshot = domain.titleSnapshot
        self.performedAt = ISO8601Codec.encode(domain.performedAt)
        self.completedAt = ISO8601Codec.encode(domain.completedAt)
        self.notes = domain.notes
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> WorkoutSession {
        WorkoutSession(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            ownerUserId: try ISO8601Codec.decodeUUID(ownerUserId, column: "owner_user_id"),
            cycleRunId: try ISO8601Codec.decodeOptionalUUID(cycleRunId, column: "cycle_run_id"),
            sessionTemplateId: try ISO8601Codec.decodeOptionalUUID(sessionTemplateId, column: "session_template_id"),
            weekNumber: weekNumber,
            dayNumber: dayNumber,
            titleSnapshot: titleSnapshot,
            performedAt: try ISO8601Codec.decode(performedAt, column: "performed_at"),
            completedAt: try ISO8601Codec.decodeOptional(completedAt, column: "completed_at"),
            notes: notes,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 11. LoggedSetRecord

public struct LoggedSetRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "logged_sets"

    public var id: String
    public var workoutSessionId: String
    public var exerciseId: String
    public var blockLabel: String
    public var exerciseOrder: Int
    public var setNumber: Int
    public var setRole: String
    public var weightValue: Double?
    public var weightUnit: String
    public var isPerHand: Bool
    public var repsCompleted: Int?
    public var repsScope: String
    public var durationSeconds: Int?
    public var heightValue: Double?
    public var heightUnit: String?
    public var rpeActual: Double?
    public var isCompleted: Bool
    public var notes: String?
    public var completedAt: String?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case workoutSessionId = "workout_session_id"
        case exerciseId = "exercise_id"
        case blockLabel = "block_label"
        case exerciseOrder = "exercise_order"
        case setNumber = "set_number"
        case setRole = "set_role"
        case weightValue = "weight_value"
        case weightUnit = "weight_unit"
        case isPerHand = "is_per_hand"
        case repsCompleted = "reps_completed"
        case repsScope = "reps_scope"
        case durationSeconds = "duration_seconds"
        case heightValue = "height_value"
        case heightUnit = "height_unit"
        case rpeActual = "rpe_actual"
        case isCompleted = "is_completed"
        case notes
        case completedAt = "completed_at"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: LoggedSet) {
        self.id = domain.id.uuidString
        self.workoutSessionId = domain.workoutSessionId.uuidString
        self.exerciseId = domain.exerciseId.uuidString
        self.blockLabel = domain.blockLabel
        self.exerciseOrder = domain.exerciseOrder
        self.setNumber = domain.setNumber
        self.setRole = domain.setRole.rawValue
        self.weightValue = domain.weightValue
        self.weightUnit = domain.weightUnit.rawValue
        self.isPerHand = domain.isPerHand
        self.repsCompleted = domain.repsCompleted
        self.repsScope = domain.repsScope.rawValue
        self.durationSeconds = domain.durationSeconds
        self.heightValue = domain.heightValue
        self.heightUnit = domain.heightUnit?.rawValue
        self.rpeActual = domain.rpeActual
        self.isCompleted = domain.isCompleted
        self.notes = domain.notes
        self.completedAt = ISO8601Codec.encode(domain.completedAt)
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> LoggedSet {
        LoggedSet(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            workoutSessionId: try ISO8601Codec.decodeUUID(workoutSessionId, column: "workout_session_id"),
            exerciseId: try ISO8601Codec.decodeUUID(exerciseId, column: "exercise_id"),
            blockLabel: blockLabel,
            exerciseOrder: exerciseOrder,
            setNumber: setNumber,
            setRole: try ISO8601Codec.decodeEnum(setRole, column: "set_role"),
            weightValue: weightValue,
            weightUnit: try ISO8601Codec.decodeEnum(weightUnit, column: "weight_unit"),
            isPerHand: isPerHand,
            repsCompleted: repsCompleted,
            repsScope: try ISO8601Codec.decodeEnum(repsScope, column: "reps_scope"),
            durationSeconds: durationSeconds,
            heightValue: heightValue,
            heightUnit: try ISO8601Codec.decodeOptionalEnum(heightUnit, column: "height_unit"),
            rpeActual: rpeActual,
            isCompleted: isCompleted,
            notes: notes,
            completedAt: try ISO8601Codec.decodeOptional(completedAt, column: "completed_at"),
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 12. VBTSetRecordingRecord

public struct VBTSetRecordingRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "vbt_set_recordings"

    public var id: String
    public var loggedSetId: String
    public var limbSide: String
    public var trackingMode: String
    public var vbtProfile: String
    public var calibrationMethod: String
    public var calibrationValueMm: Double?
    public var fps: Int
    public var videoLocalPath: String?
    public var videoPrunedAt: String?
    public var keepVideoForever: Bool
    public var rawTrajectoryPath: String?
    public var meanVelocityMps: Double?
    public var peakVelocityMps: Double?
    public var velocityLossPct: Double?
    public var meanRomCm: Double?
    public var tripodMovedWarning: Bool
    public var trackingStatus: String
    public var deviceModel: String
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case loggedSetId = "logged_set_id"
        case limbSide = "limb_side"
        case trackingMode = "tracking_mode"
        case vbtProfile = "vbt_profile"
        case calibrationMethod = "calibration_method"
        case calibrationValueMm = "calibration_value_mm"
        case fps
        case videoLocalPath = "video_local_path"
        case videoPrunedAt = "video_pruned_at"
        case keepVideoForever = "keep_video_forever"
        case rawTrajectoryPath = "raw_trajectory_path"
        case meanVelocityMps = "mean_velocity_mps"
        case peakVelocityMps = "peak_velocity_mps"
        case velocityLossPct = "velocity_loss_pct"
        case meanRomCm = "mean_rom_cm"
        case tripodMovedWarning = "tripod_moved_warning"
        case trackingStatus = "tracking_status"
        case deviceModel = "device_model"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: VBTSetRecording) {
        self.id = domain.id.uuidString
        self.loggedSetId = domain.loggedSetId.uuidString
        self.limbSide = domain.limbSide.rawValue
        self.trackingMode = domain.trackingMode.rawValue
        self.vbtProfile = domain.vbtProfile.rawValue
        self.calibrationMethod = domain.calibrationMethod.rawValue
        self.calibrationValueMm = domain.calibrationValueMm
        self.fps = domain.fps
        self.videoLocalPath = domain.videoLocalPath
        self.videoPrunedAt = ISO8601Codec.encode(domain.videoPrunedAt)
        self.keepVideoForever = domain.keepVideoForever
        self.rawTrajectoryPath = domain.rawTrajectoryPath
        self.meanVelocityMps = domain.meanVelocityMps
        self.peakVelocityMps = domain.peakVelocityMps
        self.velocityLossPct = domain.velocityLossPct
        self.meanRomCm = domain.meanRomCm
        self.tripodMovedWarning = domain.tripodMovedWarning
        self.trackingStatus = domain.trackingStatus.rawValue
        self.deviceModel = domain.deviceModel
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> VBTSetRecording {
        VBTSetRecording(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            loggedSetId: try ISO8601Codec.decodeUUID(loggedSetId, column: "logged_set_id"),
            limbSide: try ISO8601Codec.decodeEnum(limbSide, column: "limb_side"),
            trackingMode: try ISO8601Codec.decodeEnum(trackingMode, column: "tracking_mode"),
            vbtProfile: try ISO8601Codec.decodeEnum(vbtProfile, column: "vbt_profile"),
            calibrationMethod: try ISO8601Codec.decodeEnum(calibrationMethod, column: "calibration_method"),
            calibrationValueMm: calibrationValueMm,
            fps: fps,
            videoLocalPath: videoLocalPath,
            videoPrunedAt: try ISO8601Codec.decodeOptional(videoPrunedAt, column: "video_pruned_at"),
            keepVideoForever: keepVideoForever,
            rawTrajectoryPath: rawTrajectoryPath,
            meanVelocityMps: meanVelocityMps,
            peakVelocityMps: peakVelocityMps,
            velocityLossPct: velocityLossPct,
            meanRomCm: meanRomCm,
            tripodMovedWarning: tripodMovedWarning,
            trackingStatus: try ISO8601Codec.decodeEnum(trackingStatus, column: "tracking_status"),
            deviceModel: deviceModel,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}

// MARK: - 13. VBTRepRecord

public struct VBTRepRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "vbt_reps"

    public var id: String
    public var vbtSetRecordingId: String
    public var repNumber: Int
    public var startTimestampSec: Double
    public var peakTimestampSec: Double
    public var endTimestampSec: Double
    public var meanVelocityMps: Double
    public var peakVelocityMps: Double
    public var romCm: Double
    public var concentricDurationMs: Int
    public var eccentricDurationMs: Int
    public var barPathJson: String
    public var isExcluded: Bool
    public var flightTimeMs: Double?
    public var jumpHeightCm: Double?
    public var groundContactTimeMs: Double?
    public var createdAt: String
    public var updatedAt: String
    public var deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case vbtSetRecordingId = "vbt_set_recording_id"
        case repNumber = "rep_number"
        case startTimestampSec = "start_timestamp_sec"
        case peakTimestampSec = "peak_timestamp_sec"
        case endTimestampSec = "end_timestamp_sec"
        case meanVelocityMps = "mean_velocity_mps"
        case peakVelocityMps = "peak_velocity_mps"
        case romCm = "rom_cm"
        case concentricDurationMs = "concentric_duration_ms"
        case eccentricDurationMs = "eccentric_duration_ms"
        case barPathJson = "bar_path_json"
        case isExcluded = "is_excluded"
        case flightTimeMs = "flight_time_ms"
        case jumpHeightCm = "jump_height_cm"
        case groundContactTimeMs = "ground_contact_time_ms"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public init(from domain: VBTRep) throws {
        self.id = domain.id.uuidString
        self.vbtSetRecordingId = domain.vbtSetRecordingId.uuidString
        self.repNumber = domain.repNumber
        self.startTimestampSec = domain.startTimestampSec
        self.peakTimestampSec = domain.peakTimestampSec
        self.endTimestampSec = domain.endTimestampSec
        self.meanVelocityMps = domain.meanVelocityMps
        self.peakVelocityMps = domain.peakVelocityMps
        self.romCm = domain.romCm
        self.concentricDurationMs = domain.concentricDurationMs
        self.eccentricDurationMs = domain.eccentricDurationMs
        let encoded = try JSONEncoder().encode(domain.barPath)
        guard let jsonString = String(data: encoded, encoding: .utf8) else {
            throw PersistenceRecordError.invalidJSON(column: "bar_path_json")
        }
        self.barPathJson = jsonString
        self.isExcluded = domain.isExcluded
        self.flightTimeMs = domain.flightTimeMs
        self.jumpHeightCm = domain.jumpHeightCm
        self.groundContactTimeMs = domain.groundContactTimeMs
        self.createdAt = ISO8601Codec.encode(domain.createdAt)
        self.updatedAt = ISO8601Codec.encode(domain.updatedAt)
        self.deletedAt = ISO8601Codec.encode(domain.deletedAt)
    }

    public func toDomain() throws -> VBTRep {
        guard let data = barPathJson.data(using: .utf8) else {
            throw PersistenceRecordError.invalidJSON(column: "bar_path_json")
        }
        let points = try JSONDecoder().decode([BarPathPoint].self, from: data)
        return VBTRep(
            id: try ISO8601Codec.decodeUUID(id, column: "id"),
            vbtSetRecordingId: try ISO8601Codec.decodeUUID(vbtSetRecordingId, column: "vbt_set_recording_id"),
            repNumber: repNumber,
            startTimestampSec: startTimestampSec,
            peakTimestampSec: peakTimestampSec,
            endTimestampSec: endTimestampSec,
            meanVelocityMps: meanVelocityMps,
            peakVelocityMps: peakVelocityMps,
            romCm: romCm,
            concentricDurationMs: concentricDurationMs,
            eccentricDurationMs: eccentricDurationMs,
            barPath: points,
            isExcluded: isExcluded,
            flightTimeMs: flightTimeMs,
            jumpHeightCm: jumpHeightCm,
            groundContactTimeMs: groundContactTimeMs,
            createdAt: try ISO8601Codec.decode(createdAt, column: "created_at"),
            updatedAt: try ISO8601Codec.decode(updatedAt, column: "updated_at"),
            deletedAt: try ISO8601Codec.decodeOptional(deletedAt, column: "deleted_at")
        )
    }
}
