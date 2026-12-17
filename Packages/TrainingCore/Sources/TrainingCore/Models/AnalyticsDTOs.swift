import Foundation

public struct VelocityDeltaSummary: Codable, Equatable, Hashable, Sendable {
    public let targetLoadKg: Double
    public let previousMeanMps: Double
    public let currentMeanMps: Double
    public let deltaMps: Double
    public let percentChange: Double
    public let summaryText: String

    public init(
        targetLoadKg: Double,
        previousMeanMps: Double,
        currentMeanMps: Double,
        deltaMps: Double,
        percentChange: Double,
        summaryText: String
    ) {
        self.targetLoadKg = targetLoadKg
        self.previousMeanMps = previousMeanMps
        self.currentMeanMps = currentMeanMps
        self.deltaMps = deltaMps
        self.percentChange = percentChange
        self.summaryText = summaryText
    }
}

public struct CycleSummaryDTO: Codable, Equatable, Hashable, Sendable {
    public let cycleRunId: UUID
    public let cycleName: String
    public let runNumber: Int
    public let completedSessions: Int
    public let plannedSessions: Int
    public let totalVolumeKg: Double

    public init(
        cycleRunId: UUID,
        cycleName: String,
        runNumber: Int,
        completedSessions: Int,
        plannedSessions: Int,
        totalVolumeKg: Double
    ) {
        self.cycleRunId = cycleRunId
        self.cycleName = cycleName
        self.runNumber = runNumber
        self.completedSessions = completedSessions
        self.plannedSessions = plannedSessions
        self.totalVolumeKg = totalVolumeKg
    }
}

public struct ExerciseTrendDTO: Codable, Equatable, Hashable, Sendable {
    public let exerciseId: UUID
    public let exerciseName: String
    public let bestEstimated1RMKg: Double?
    public let latestVelocityDelta: VelocityDeltaSummary?
    public let leftRightAsymmetryPct: Double?

    public init(
        exerciseId: UUID,
        exerciseName: String,
        bestEstimated1RMKg: Double? = nil,
        latestVelocityDelta: VelocityDeltaSummary? = nil,
        leftRightAsymmetryPct: Double? = nil
    ) {
        self.exerciseId = exerciseId
        self.exerciseName = exerciseName
        self.bestEstimated1RMKg = bestEstimated1RMKg
        self.latestVelocityDelta = latestVelocityDelta
        self.leftRightAsymmetryPct = leftRightAsymmetryPct
    }
}
