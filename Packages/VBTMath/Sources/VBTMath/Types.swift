import Foundation

public enum CalibrationError: Error, Equatable, Sendable {
    case invalidScaleInput
}

public struct RawTrackSample: Codable, Equatable, Hashable, Sendable {
    public let timestampSec: Double
    public let xPx: Double
    public let yPx: Double
    public let confidence: Double

    public init(timestampSec: Double, xPx: Double, yPx: Double, confidence: Double) {
        self.timestampSec = timestampSec
        self.xPx = xPx
        self.yPx = yPx
        self.confidence = confidence
    }
}

public struct MetricTrackSample: Codable, Equatable, Hashable, Sendable {
    public let timestampSec: Double
    public let xMeters: Double
    public let yMeters: Double

    public init(timestampSec: Double, xMeters: Double, yMeters: Double) {
        self.timestampSec = timestampSec
        self.xMeters = xMeters
        self.yMeters = yMeters
    }
}
