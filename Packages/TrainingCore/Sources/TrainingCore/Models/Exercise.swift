import Foundation

public enum ExerciseCategory: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case strength
    case power
    case conditioning
    case mobility
    case isometric
    case plyometric
}

public enum EquipmentType: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case barbell
    case dumbbellSingle = "dumbbell_single"
    case dumbbellPair = "dumbbell_pair"
    case kettlebell
    case plate
    case medicineBall = "medicine_ball"
    case cable
    case machine
    case band
    case suspension
    case bodyweight
    case other
}

public enum MovementPattern: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case squat
    case hinge
    case pushHorizontal = "push_horizontal"
    case pushVertical = "push_vertical"
    case pullHorizontal = "pull_horizontal"
    case pullVertical = "pull_vertical"
    case olympic
    case core
    case carry
    case mobility
    case jump
}

public enum MetricType: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case reps
    case duration
}

public enum VBTMode: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case barbellPlate = "barbell_plate"
    case dumbbellPose = "dumbbell_pose"
    case none
}

public enum VBTProfile: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case standardStrength = "standard_strength"
    case olympicPull = "olympic_pull"
    case jump
    case none
}

public struct Exercise: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var ownerUserId: UUID?
    public var name: String
    public var category: ExerciseCategory
    public var equipmentType: EquipmentType
    public var movementPattern: MovementPattern
    public var isUnilateral: Bool
    public var defaultMetric: MetricType
    public var defaultVbtMode: VBTMode
    public var vbtProfile: VBTProfile
    public var isCustom: Bool
    public var notes: String?
    public var videoURL: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        ownerUserId: UUID? = nil,
        name: String,
        category: ExerciseCategory,
        equipmentType: EquipmentType,
        movementPattern: MovementPattern,
        isUnilateral: Bool = false,
        defaultMetric: MetricType = .reps,
        defaultVbtMode: VBTMode = .none,
        vbtProfile: VBTProfile = .none,
        isCustom: Bool = false,
        notes: String? = nil,
        videoURL: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.ownerUserId = ownerUserId
        self.name = name
        self.category = category
        self.equipmentType = equipmentType
        self.movementPattern = movementPattern
        self.isUnilateral = isUnilateral
        self.defaultMetric = defaultMetric
        self.defaultVbtMode = defaultVbtMode
        self.vbtProfile = vbtProfile
        self.isCustom = isCustom
        self.notes = notes
        self.videoURL = videoURL
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}
