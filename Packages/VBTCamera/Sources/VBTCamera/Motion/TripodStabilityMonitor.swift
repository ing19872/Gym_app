import Foundation

#if canImport(CoreMotion) && os(iOS)
import CoreMotion
#endif

/// Snapshot of tripod portrait alignment and mid-set movement stability.
public struct StabilityState: Equatable, Hashable, Sendable {
    public let isLevel: Bool
    public let tiltDegrees: Double
    public let tripodMovedWarning: Bool

    public init(isLevel: Bool, tiltDegrees: Double, tripodMovedWarning: Bool) {
        self.isLevel = isLevel
        self.tiltDegrees = tiltDegrees
        self.tripodMovedWarning = tripodMovedWarning
    }
}

/// Evaluates tripod portrait levelness (`±3.0°`) and latches a movement warning if the phone
/// experiences an impulse (`> 0.18 G`) while recording is active.
public final class TripodStabilityMonitor: @unchecked Sendable {
    public static let levelThresholdDegrees: Double = 3.0
    public static let movementThresholdG: Double = 0.18

    private let lock = NSLock()
    private var latchedWarning = false

    #if canImport(CoreMotion) && os(iOS)
    private let motionManager = CMMotionManager()
    #endif

    public init() {}

    /// Evaluates gravity vector tilt from upright portrait `(0, -1, 0)` and latches
    /// `tripodMovedWarning` if `isRecording` is true and `userAccelMagnitude > 0.18 G`.
    public func evaluate(
        gravityX: Double,
        gravityY: Double,
        gravityZ: Double,
        userAccelMagnitude: Double,
        isRecording: Bool
    ) -> StabilityState {
        let gNorm = sqrt(gravityX * gravityX + gravityY * gravityY + gravityZ * gravityZ)
        let tiltDegrees: Double
        if gNorm.isFinite, gNorm > 1e-6 {
            // Upright portrait gravity aligns with (0, -1, 0); clamp dot product for acos safety.
            let cosAngle = min(1.0, max(-1.0, -gravityY / gNorm))
            tiltDegrees = acos(cosAngle) * 180.0 / .pi
        } else {
            tiltDegrees = 0.0
        }

        let isLevel = tiltDegrees <= Self.levelThresholdDegrees

        lock.lock()
        if isRecording, userAccelMagnitude.isFinite, userAccelMagnitude > Self.movementThresholdG {
            latchedWarning = true
        }
        let warning = latchedWarning
        lock.unlock()

        return StabilityState(
            isLevel: isLevel,
            tiltDegrees: tiltDegrees,
            tripodMovedWarning: warning
        )
    }

    /// Clears any latched tripod-movement warning between sets.
    public func resetWarning() {
        lock.lock()
        latchedWarning = false
        lock.unlock()
    }

    #if canImport(CoreMotion) && os(iOS)
    public func startMonitoring(
        isRecordingProvider: @escaping @Sendable () -> Bool,
        onUpdate: @escaping @Sendable (StabilityState) -> Void
    ) {
        guard motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        let queue = OperationQueue()
        queue.name = "com.gymapp.tripod-stability"
        queue.maxConcurrentOperationCount = 1

        motionManager.startDeviceMotionUpdates(to: queue) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let g = motion.gravity
            let a = motion.userAcceleration
            let accelMag = sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
            let state = self.evaluate(
                gravityX: g.x,
                gravityY: g.y,
                gravityZ: g.z,
                userAccelMagnitude: accelMag,
                isRecording: isRecordingProvider()
            )
            onUpdate(state)
        }
    }

    public func stopMonitoring() {
        motionManager.stopDeviceMotionUpdates()
    }
    #endif
}
