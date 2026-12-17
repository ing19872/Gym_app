import CoreVideo
import Foundation
import VBTMath

/// Abstraction over CoreML equipment detection, Vision human body pose, and manual object tracking.
public protocol TargetTracker: AnyObject, Sendable {
    /// Processes a single video frame and returns a pixel-space detection (`xPx`, `yPx` in top-left origin)
    /// or `nil` when no confident target is visible.
    func process(pixelBuffer: CVPixelBuffer, timestampSec: Double) -> RawTrackSample?

    /// Clears any internal track-lock state between sets or before offline refinement.
    func reset()
}

/// Sendable wrapper for handing a retained `CVPixelBuffer` across a single-in-flight inference gate.
public struct SendablePixelBuffer: @unchecked Sendable {
    public let pixelBuffer: CVPixelBuffer

    public init(_ pixelBuffer: CVPixelBuffer) {
        self.pixelBuffer = pixelBuffer
    }
}
