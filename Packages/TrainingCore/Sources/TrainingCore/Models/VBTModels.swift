import Foundation

public enum LimbSide: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case bilateral
    case left
    case right
}

public enum TrackingMode: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case barbellPlate = "barbell_plate"
    case dumbbellPose = "dumbbell_pose"
    case coremlObject = "coreml_object"
    case manualObject = "manual_object"
}

public enum CalibrationMethod: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case plateDiameter = "plate_diameter"
    case lidarOneshot = "lidar_oneshot"
    case heightSkeleton = "height_skeleton"
    case referenceLength = "reference_length"
}

public enum TrackingStatus: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case ok
    case partial
    case failed
    case pendingRefinement = "pending_refinement"
}

public struct BarPathPoint: Codable, Equatable, Hashable, Sendable {
    public let xMeters: Double
    public let yMeters: Double

    public init(xMeters: Double, yMeters: Double) {
        self.xMeters = xMeters
        self.yMeters = yMeters
    }
}

public struct VBTSetRecording: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let loggedSetId: UUID
    public var limbSide: LimbSide
    public var trackingMode: TrackingMode
    public var vbtProfile: VBTProfile
    public var calibrationMethod: CalibrationMethod
    public var calibrationValueMm: Double?
    public var fps: Int
    public var videoLocalPath: String?
    public var videoPrunedAt: Date?
    public var keepVideoForever: Bool
    public var rawTrajectoryPath: String?
    public var meanVelocityMps: Double?
    public var peakVelocityMps: Double?
    public var velocityLossPct: Double?
    public var meanRomCm: Double?
    public var tripodMovedWarning: Bool
    public var trackingStatus: TrackingStatus
    public var deviceModel: String
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        loggedSetId: UUID,
        limbSide: LimbSide = .bilateral,
        trackingMode: TrackingMode,
        vbtProfile: VBTProfile,
        calibrationMethod: CalibrationMethod,
        calibrationValueMm: Double? = nil,
        fps: Int = 60,
        videoLocalPath: String? = nil,
        videoPrunedAt: Date? = nil,
        keepVideoForever: Bool = false,
        rawTrajectoryPath: String? = nil,
        meanVelocityMps: Double? = nil,
        peakVelocityMps: Double? = nil,
        velocityLossPct: Double? = nil,
        meanRomCm: Double? = nil,
        tripodMovedWarning: Bool = false,
        trackingStatus: TrackingStatus = .ok,
        deviceModel: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.loggedSetId = loggedSetId
        self.limbSide = limbSide
        self.trackingMode = trackingMode
        self.vbtProfile = vbtProfile
        self.calibrationMethod = calibrationMethod
        self.calibrationValueMm = calibrationValueMm
        self.fps = fps
        self.videoLocalPath = videoLocalPath
        self.videoPrunedAt = videoPrunedAt
        self.keepVideoForever = keepVideoForever
        self.rawTrajectoryPath = rawTrajectoryPath
        self.meanVelocityMps = meanVelocityMps
        self.peakVelocityMps = peakVelocityMps
        self.velocityLossPct = velocityLossPct
        self.meanRomCm = meanRomCm
        self.tripodMovedWarning = tripodMovedWarning
        self.trackingStatus = trackingStatus
        self.deviceModel = deviceModel
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

public struct VBTRep: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let vbtSetRecordingId: UUID
    public var repNumber: Int
    public var startTimestampSec: Double
    public var peakTimestampSec: Double
    public var endTimestampSec: Double
    public var meanVelocityMps: Double
    public var peakVelocityMps: Double
    public var romCm: Double
    public var concentricDurationMs: Int
    public var eccentricDurationMs: Int
    public var barPath: [BarPathPoint]
    public var isExcluded: Bool
    public var flightTimeMs: Double?
    public var jumpHeightCm: Double?
    public var groundContactTimeMs: Double?
    public let createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public init(
        id: UUID = UUID(),
        vbtSetRecordingId: UUID,
        repNumber: Int,
        startTimestampSec: Double,
        peakTimestampSec: Double,
        endTimestampSec: Double,
        meanVelocityMps: Double,
        peakVelocityMps: Double,
        romCm: Double,
        concentricDurationMs: Int,
        eccentricDurationMs: Int,
        barPath: [BarPathPoint] = [],
        isExcluded: Bool = false,
        flightTimeMs: Double? = nil,
        jumpHeightCm: Double? = nil,
        groundContactTimeMs: Double? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.vbtSetRecordingId = vbtSetRecordingId
        self.repNumber = repNumber
        self.startTimestampSec = startTimestampSec
        self.peakTimestampSec = peakTimestampSec
        self.endTimestampSec = endTimestampSec
        self.meanVelocityMps = meanVelocityMps
        self.peakVelocityMps = peakVelocityMps
        self.romCm = romCm
        self.concentricDurationMs = concentricDurationMs
        self.eccentricDurationMs = eccentricDurationMs
        self.barPath = barPath
        self.isExcluded = isExcluded
        self.flightTimeMs = flightTimeMs
        self.jumpHeightCm = jumpHeightCm
        self.groundContactTimeMs = groundContactTimeMs
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}
