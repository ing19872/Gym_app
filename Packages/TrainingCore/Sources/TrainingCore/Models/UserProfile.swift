import Foundation

public enum WeightUnit: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case lb
    case kg
}

public enum LengthUnit: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case inches = "in"
    case centimetres = "cm"
}

public enum UserRole: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case athlete
    case coach
    case admin
}

public struct UserProfile: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var displayName: String
    public var role: UserRole
    public var preferredWeightUnit: WeightUnit
    public var heightCm: Double?
    public var videoStorageCapMB: Int
    public var videoRetentionDays: Int
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        displayName: String,
        role: UserRole = .athlete,
        preferredWeightUnit: WeightUnit = .lb,
        heightCm: Double? = nil,
        videoStorageCapMB: Int = 5120,
        videoRetentionDays: Int = 30,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.role = role
        self.preferredWeightUnit = preferredWeightUnit
        self.heightCm = heightCm
        self.videoStorageCapMB = videoStorageCapMB
        self.videoRetentionDays = videoRetentionDays
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}
