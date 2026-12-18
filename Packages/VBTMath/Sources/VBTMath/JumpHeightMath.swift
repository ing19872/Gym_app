import Foundation

public enum JumpTrackingMode: String, Codable, Sendable, CaseIterable {
    case velocity
    case jumpHeight
}

public struct JumpMetrics: Equatable, Sendable {
    public let flightTimeSeconds: Double
    public let jumpHeightMeters: Double
    public let jumpHeightCm: Double
    public let takeoffVelocityMps: Double
    public let reactiveStrengthIndex: Double?

    public init(
        flightTimeSeconds: Double,
        jumpHeightMeters: Double,
        jumpHeightCm: Double,
        takeoffVelocityMps: Double,
        reactiveStrengthIndex: Double?
    ) {
        self.flightTimeSeconds = flightTimeSeconds
        self.jumpHeightMeters = jumpHeightMeters
        self.jumpHeightCm = jumpHeightCm
        self.takeoffVelocityMps = takeoffVelocityMps
        self.reactiveStrengthIndex = reactiveStrengthIndex
    }
}

public enum JumpHeightMath {
    /// Standard gravitational acceleration (m/s^2).
    public static let gravityMps2: Double = 9.80665

    /// Computes vertical jump height in meters from flight time: h = (1/8) * g * t^2.
    public static func jumpHeightMeters(
        flightTimeSeconds: Double,
        gravity: Double = gravityMps2
    ) -> Double {
        guard flightTimeSeconds > 0, flightTimeSeconds.isFinite, gravity > 0 else { return 0 }
        return 0.125 * gravity * flightTimeSeconds * flightTimeSeconds
    }

    /// Computes vertical jump height in centimeters from flight time.
    public static func jumpHeightCm(
        flightTimeSeconds: Double,
        gravity: Double = gravityMps2
    ) -> Double {
        jumpHeightMeters(flightTimeSeconds: flightTimeSeconds, gravity: gravity) * 100.0
    }

    /// Computes theoretical takeoff velocity (m/s) from flight time: v = 0.5 * g * t.
    public static func takeoffVelocityMps(
        flightTimeSeconds: Double,
        gravity: Double = gravityMps2
    ) -> Double {
        guard flightTimeSeconds > 0, flightTimeSeconds.isFinite, gravity > 0 else { return 0 }
        return 0.5 * gravity * flightTimeSeconds
    }

    /// Computes Reactive Strength Index (RSI = jump height in meters / ground contact time in seconds).
    public static func reactiveStrengthIndex(
        jumpHeightMeters: Double,
        groundContactSeconds: Double
    ) -> Double? {
        guard jumpHeightMeters > 0, groundContactSeconds > 0,
              jumpHeightMeters.isFinite, groundContactSeconds.isFinite else {
            return nil
        }
        return jumpHeightMeters / groundContactSeconds
    }

    /// Convenience bundle for UI/review cards.
    public static func metrics(
        flightTimeSeconds: Double,
        groundContactSeconds: Double? = nil,
        gravity: Double = gravityMps2
    ) -> JumpMetrics {
        let heightM = jumpHeightMeters(flightTimeSeconds: flightTimeSeconds, gravity: gravity)
        let heightCm = heightM * 100.0
        let vTakeoff = takeoffVelocityMps(flightTimeSeconds: flightTimeSeconds, gravity: gravity)
        let rsi = groundContactSeconds.flatMap {
            reactiveStrengthIndex(jumpHeightMeters: heightM, groundContactSeconds: $0)
        }
        return JumpMetrics(
            flightTimeSeconds: flightTimeSeconds,
            jumpHeightMeters: heightM,
            jumpHeightCm: heightCm,
            takeoffVelocityMps: vTakeoff,
            reactiveStrengthIndex: rsi
        )
    }
}
