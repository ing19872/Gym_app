import CoreGraphics
import Foundation
import TrainingCore
import VBTMath

#if canImport(ARKit) && os(iOS)
import ARKit
#endif

public enum LiDARCalibrationError: Error, Equatable, Sendable {
    case unsupportedDevice
    case noValidDepthSamples
    case timedOut
}

/// One-shot pre-lift LiDAR depth calibrator for iPad Pro M2 (and other LiDAR devices).
///
/// Captures a single `.sceneDepth` frame, computes the median depth across a 5×5 neighbourhood
/// around the target point (rejecting background wall outliers), derives `metersPerPixel` from
/// `camera.intrinsics.columns.1.y`, and immediately pauses `ARSession` in a `defer` block so
/// the rear camera is completely free for the 60/120 fps `AVCaptureSession`.
public enum OneShotLiDARCalibrator: Sendable {
    /// Computes the median of positive, finite depth samples (in metres), rejecting background outliers.
    public static func medianDepth(from samples: [Double]) -> Double? {
        let valid = samples.filter { $0.isFinite && $0 > 0 }.sorted()
        guard !valid.isEmpty else { return nil }
        let mid = valid.count / 2
        if valid.count.isMultiple(of: 2) {
            return 0.5 * (valid[mid - 1] + valid[mid])
        }
        return valid[mid]
    }

    /// Converts sampled LiDAR depths (metres) and vertical focal length (pixels) into a `CalibrationResult`.
    public static func calibrationResult(
        depthSamples: [Double],
        focalLengthPx: Double
    ) throws -> CalibrationResult {
        guard let depthMeters = medianDepth(from: depthSamples) else {
            throw LiDARCalibrationError.noValidDepthSamples
        }
        let mpp = try ScaleCalibrator.metersPerPixel(
            depthMeters: depthMeters,
            focalLengthPx: focalLengthPx
        )
        return CalibrationResult(
            metersPerPixel: mpp,
            method: .lidarOneshot,
            calibrationValueMm: depthMeters * 1000.0
        )
    }

    #if canImport(ARKit) && os(iOS)
    public static var isSupported: Bool {
        ARWorldTrackingConfiguration.isSupported
            && ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
    }

    /// Runs a temporary `ARSession` with `.sceneDepth`, samples a 5×5 depth patch at
    /// `targetNormalizedPoint` (`[0, 1] × [0, 1]` in camera image coordinates), and tears down
    /// the session before returning.
    @MainActor
    public static func calibrate(
        targetNormalizedPoint: CGPoint = CGPoint(x: 0.5, y: 0.5),
        timeoutSec: Double = 3.0
    ) async throws -> CalibrationResult {
        guard isSupported else {
            throw LiDARCalibrationError.unsupportedDevice
        }

        let session = ARSession()
        let delegate = LiDARCaptureDelegate(targetNormalizedPoint: targetNormalizedPoint)
        session.delegate = delegate

        let configuration = ARWorldTrackingConfiguration()
        configuration.frameSemantics.insert(.sceneDepth)

        defer {
            session.pause()
            session.delegate = nil
        }

        session.run(configuration, options: [.resetTracking, .removeExistingAnchors])

        return try await withThrowingTaskGroup(of: CalibrationResult.self) { group in
            group.addTask {
                try await withTaskCancellationHandler {
                    try await delegate.waitForResult()
                } onCancel: {
                    delegate.cancel()
                }
            }
            group.addTask {
                try await Task.sleep(for: .seconds(max(0.2, timeoutSec)))
                throw LiDARCalibrationError.timedOut
            }

            let first = try await group.next()!
            group.cancelAll()
            return first
        }
    }
    #endif
}

#if canImport(ARKit) && os(iOS)
private final class LiDARCaptureDelegate: NSObject, ARSessionDelegate, @unchecked Sendable {
    private let targetNormalizedPoint: CGPoint
    private let lock = NSLock()
    private var continuation: CheckedContinuation<CalibrationResult, Error>?
    private var bufferedOutcome: Result<CalibrationResult, Error>?
    private var settled = false

    init(targetNormalizedPoint: CGPoint) {
        self.targetNormalizedPoint = targetNormalizedPoint
    }

    func waitForResult() async throws -> CalibrationResult {
        try await withCheckedThrowingContinuation { cont in
            if let early = attachOrTakeBuffered(cont) {
                cont.resume(with: early)
            }
        }
    }

    func cancel() {
        finish(with: .failure(CancellationError()))
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard let depthMap = frame.sceneDepth?.depthMap else { return }
        let samples = Self.samplePatch(depthMap: depthMap, normalizedPoint: targetNormalizedPoint, radius: 2)
        guard !samples.isEmpty else { return }

        let focalLengthPx = Double(frame.camera.intrinsics.columns.1.y)
        do {
            let result = try OneShotLiDARCalibrator.calibrationResult(
                depthSamples: samples,
                focalLengthPx: focalLengthPx
            )
            finish(with: .success(result))
        } catch {
            // Keep waiting for a clean depth frame until timeout.
        }
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        finish(with: .failure(error))
    }

    private func attachOrTakeBuffered(_ cont: CheckedContinuation<CalibrationResult, Error>) -> Result<CalibrationResult, Error>? {
        lock.lock()
        defer { lock.unlock() }
        if let outcome = bufferedOutcome {
            bufferedOutcome = nil
            return outcome
        }
        continuation = cont
        return nil
    }

    private func finish(with outcome: Result<CalibrationResult, Error>) {
        lock.lock()
        guard !settled else {
            lock.unlock()
            return
        }
        settled = true
        let cont = continuation
        continuation = nil
        if cont == nil {
            bufferedOutcome = outcome
        }
        lock.unlock()
        cont?.resume(with: outcome)
    }

    private static func samplePatch(
        depthMap: CVPixelBuffer,
        normalizedPoint: CGPoint,
        radius: Int
    ) -> [Double] {
        guard CVPixelBufferGetPixelFormatType(depthMap) == kCVPixelFormatType_DepthFloat32 else {
            return []
        }
        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) }

        let width = CVPixelBufferGetWidth(depthMap)
        let height = CVPixelBufferGetHeight(depthMap)
        guard width > 0, height > 0, let baseAddress = CVPixelBufferGetBaseAddress(depthMap) else {
            return []
        }

        let bytesPerRow = CVPixelBufferGetBytesPerRow(depthMap)
        let cx = min(max(Int((normalizedPoint.x * Double(width)).rounded()), 0), width - 1)
        let cy = min(max(Int((normalizedPoint.y * Double(height)).rounded()), 0), height - 1)

        var values: [Double] = []
        values.reserveCapacity((2 * radius + 1) * (2 * radius + 1))

        for dy in -radius...radius {
            let y = cy + dy
            guard y >= 0, y < height else { continue }
            let rowPtr = baseAddress.advanced(by: y * bytesPerRow).assumingMemoryBound(to: Float32.self)
            for dx in -radius...radius {
                let x = cx + dx
                guard x >= 0, x < width else { continue }
                let d = Double(rowPtr[x])
                if d.isFinite, d > 0 {
                    values.append(d)
                }
            }
        }
        return values
    }
}
#endif
