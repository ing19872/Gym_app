import Foundation

public enum CycleRunStatus: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case active
    case completed
    case abandoned
}

public struct CycleRun: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let ownerUserId: UUID
    public let cycleTemplateId: UUID
    public let runNumber: Int
    public let startedAt: Date
    public var completedAt: Date?
    public var status: CycleRunStatus
    public var notes: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        ownerUserId: UUID,
        cycleTemplateId: UUID,
        runNumber: Int,
        startedAt: Date = Date(),
        completedAt: Date? = nil,
        status: CycleRunStatus = .active,
        notes: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.ownerUserId = ownerUserId
        self.cycleTemplateId = cycleTemplateId
        self.runNumber = runNumber
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.status = status
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

public struct WorkoutSession: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let ownerUserId: UUID
    public let cycleRunId: UUID?
    public let sessionTemplateId: UUID?
    public let weekNumber: Int?
    public let dayNumber: Int?
    public var titleSnapshot: String
    public var performedAt: Date
    public var completedAt: Date?
    public var notes: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        ownerUserId: UUID,
        cycleRunId: UUID? = nil,
        sessionTemplateId: UUID? = nil,
        weekNumber: Int? = nil,
        dayNumber: Int? = nil,
        titleSnapshot: String,
        performedAt: Date = Date(),
        completedAt: Date? = nil,
        notes: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.ownerUserId = ownerUserId
        self.cycleRunId = cycleRunId
        self.sessionTemplateId = sessionTemplateId
        self.weekNumber = weekNumber
        self.dayNumber = dayNumber
        self.titleSnapshot = titleSnapshot
        self.performedAt = performedAt
        self.completedAt = completedAt
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

public struct LoggedSet: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let workoutSessionId: UUID
    public let exerciseId: UUID
    public var blockLabel: String
    public var exerciseOrder: Int
    public var setNumber: Int
    public var setRole: SetRole
    public var weightValue: Double?
    public var weightUnit: WeightUnit
    public var isPerHand: Bool
    public var repsCompleted: Int?
    public var repsScope: RepsScope
    public var durationSeconds: Int?
    public var heightValue: Double?
    public var heightUnit: LengthUnit?
    public var rpeActual: Double?
    public var isCompleted: Bool
    public var notes: String?
    public var completedAt: Date?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        workoutSessionId: UUID,
        exerciseId: UUID,
        blockLabel: String,
        exerciseOrder: Int,
        setNumber: Int,
        setRole: SetRole = .working,
        weightValue: Double? = nil,
        weightUnit: WeightUnit = .lb,
        isPerHand: Bool = false,
        repsCompleted: Int? = nil,
        repsScope: RepsScope = .total,
        durationSeconds: Int? = nil,
        heightValue: Double? = nil,
        heightUnit: LengthUnit? = nil,
        rpeActual: Double? = nil,
        isCompleted: Bool = false,
        notes: String? = nil,
        completedAt: Date? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.workoutSessionId = workoutSessionId
        self.exerciseId = exerciseId
        self.blockLabel = blockLabel
        self.exerciseOrder = exerciseOrder
        self.setNumber = setNumber
        self.setRole = setRole
        self.weightValue = weightValue
        self.weightUnit = weightUnit
        self.isPerHand = isPerHand
        self.repsCompleted = repsCompleted
        self.repsScope = repsScope
        self.durationSeconds = durationSeconds
        self.heightValue = heightValue
        self.heightUnit = heightUnit
        self.rpeActual = rpeActual
        self.isCompleted = isCompleted
        self.notes = notes
        self.completedAt = completedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}
