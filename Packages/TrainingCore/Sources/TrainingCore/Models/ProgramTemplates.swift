import Foundation

public enum BlockType: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case straight
    case superset
    case circuit
}

public enum SetRole: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case warmup
    case build
    case topSetRM = "top_set_rm"
    case backoff
    case hard
    case barOnly = "bar_only"
    case bwOnly = "bw_only"
    case working
}

public enum RepsScope: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case total
    case each
}

public enum LoadPrescriptionType: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case manual
    case percentTopSet = "percent_top_set"
    case percent1RM = "percent_1rm"
}

public struct Program: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let ownerUserId: UUID
    public var name: String
    public var description: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        ownerUserId: UUID,
        name: String,
        description: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.ownerUserId = ownerUserId
        self.name = name
        self.description = description
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

public struct CycleTemplate: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let ownerUserId: UUID
    public var programId: UUID?
    public var name: String
    public var orderIndex: Int
    public var weeksCount: Int
    public var daysPerWeek: Int
    public var notes: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        ownerUserId: UUID,
        programId: UUID? = nil,
        name: String,
        orderIndex: Int = 0,
        weeksCount: Int = 3,
        daysPerWeek: Int = 3,
        notes: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.ownerUserId = ownerUserId
        self.programId = programId
        self.name = name
        self.orderIndex = orderIndex
        self.weeksCount = weeksCount
        self.daysPerWeek = daysPerWeek
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

public struct SessionTemplate: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let ownerUserId: UUID
    public var cycleTemplateId: UUID?
    public var weekNumber: Int?
    public var dayNumber: Int?
    public var title: String
    public var notes: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        ownerUserId: UUID,
        cycleTemplateId: UUID? = nil,
        weekNumber: Int? = nil,
        dayNumber: Int? = nil,
        title: String,
        notes: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.ownerUserId = ownerUserId
        self.cycleTemplateId = cycleTemplateId
        self.weekNumber = weekNumber
        self.dayNumber = dayNumber
        self.title = title
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

public struct BlockTemplate: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let sessionTemplateId: UUID
    public var label: String
    public var orderIndex: Int
    public var blockType: BlockType
    public var notes: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        sessionTemplateId: UUID,
        label: String,
        orderIndex: Int,
        blockType: BlockType = .straight,
        notes: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.sessionTemplateId = sessionTemplateId
        self.label = label
        self.orderIndex = orderIndex
        self.blockType = blockType
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

public struct ExercisePrescription: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let blockTemplateId: UUID
    public var exerciseId: UUID
    public var orderIndex: Int
    public var tempo: String?
    public var cues: String?
    public var restSeconds: Int?
    public var videoURL: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        blockTemplateId: UUID,
        exerciseId: UUID,
        orderIndex: Int,
        tempo: String? = nil,
        cues: String? = nil,
        restSeconds: Int? = nil,
        videoURL: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.blockTemplateId = blockTemplateId
        self.exerciseId = exerciseId
        self.orderIndex = orderIndex
        self.tempo = tempo
        self.cues = cues
        self.restSeconds = restSeconds
        self.videoURL = videoURL
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

public struct SetPrescription: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let exercisePrescriptionId: UUID
    public var setNumber: Int
    public var setRole: SetRole
    public var targetReps: Int?
    public var repsScope: RepsScope
    public var isAmrap: Bool
    public var targetDurationMinSec: Int?
    public var targetDurationMaxSec: Int?
    public var targetRpe: Double?
    public var loadPrescriptionType: LoadPrescriptionType
    public var loadPercentage: Double?
    public var loadHint: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        exercisePrescriptionId: UUID,
        setNumber: Int,
        setRole: SetRole = .working,
        targetReps: Int? = nil,
        repsScope: RepsScope = .total,
        isAmrap: Bool = false,
        targetDurationMinSec: Int? = nil,
        targetDurationMaxSec: Int? = nil,
        targetRpe: Double? = nil,
        loadPrescriptionType: LoadPrescriptionType = .manual,
        loadPercentage: Double? = nil,
        loadHint: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.exercisePrescriptionId = exercisePrescriptionId
        self.setNumber = setNumber
        self.setRole = setRole
        self.targetReps = targetReps
        self.repsScope = repsScope
        self.isAmrap = isAmrap
        self.targetDurationMinSec = targetDurationMinSec
        self.targetDurationMaxSec = targetDurationMaxSec
        self.targetRpe = targetRpe
        self.loadPrescriptionType = loadPrescriptionType
        self.loadPercentage = loadPercentage
        self.loadHint = loadHint
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}
