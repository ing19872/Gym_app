import CoreVideo
import Foundation
import VBTMath

/// Real-time HUD snapshot emitted by `LiveSessionProcessor` while a set is being recorded.
public struct LiveHUDMetrics: Equatable, Hashable, Sendable {
    public let latestVelocityMps: Double
    public let repCount: Int
    public let skippedLiveFrameCount: Int
    public let needsPostStopRefinement: Bool

    public init(
        latestVelocityMps: Double,
        repCount: Int,
        skippedLiveFrameCount: Int,
        needsPostStopRefinement: Bool
    ) {
        self.latestVelocityMps = latestVelocityMps
        self.repCount = repCount
        self.skippedLiveFrameCount = skippedLiveFrameCount
        self.needsPostStopRefinement = needsPostStopRefinement
    }
}

/// Non-blocking single-in-flight live tracking gate for 60/120 fps capture.
///
/// Whenever `inferenceQueue` is still busy with the previous frame, incoming frames are immediately
/// dropped from *live HUD* inference (`skippedLiveFrameCount += 1`, `needsPostStopRefinement = true`),
/// guaranteeing zero unbounded queue growth and zero capture-pipeline stalls while the full-rate
/// video is safely written to disk for `OfflineVideoRefiner`.
public final class LiveSessionProcessor: @unchecked Sendable {
    private let tracker: any TargetTracker
    private let metersPerPixel: Double
    private let frameHeightPx: Double
    private let profile: SegmentationProfile
    private let smoothingWindow: Int
    private let hudRecomputeIntervalSec: Double = 0.10
    private let inferenceQueue = DispatchQueue(label: "com.gymapp.vbt.live-inference", qos: .userInitiated)

    private let lock = NSLock()
    private var generation: UInt64 = 0
    private var isBusy = false
    private var idleContinuations: [CheckedContinuation<Void, Never>] = []
    private var samples: [RawTrackSample] = []
    private var lastHUDRecomputeTimestampSec: Double = -.infinity
    private var _processedFrameCount = 0
    private var _skippedLiveFrameCount = 0
    private var _latestMetrics = LiveHUDMetrics(
        latestVelocityMps: 0.0,
        repCount: 0,
        skippedLiveFrameCount: 0,
        needsPostStopRefinement: false
    )
    private var _onHUDUpdate: (@Sendable (LiveHUDMetrics) -> Void)?

    public var onHUDUpdate: (@Sendable (LiveHUDMetrics) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _onHUDUpdate
        }
        set {
            lock.lock()
            _onHUDUpdate = newValue
            lock.unlock()
        }
    }

    public init(
        tracker: any TargetTracker,
        metersPerPixel: Double,
        frameHeightPx: Double,
        profile: SegmentationProfile,
        smoothingWindow: Int = 9
    ) {
        self.tracker = tracker
        self.metersPerPixel = metersPerPixel
        self.frameHeightPx = frameHeightPx
        self.profile = profile
        self.smoothingWindow = smoothingWindow
    }

    public var processedFrameCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return _processedFrameCount
    }

    public var skippedLiveFrameCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return _skippedLiveFrameCount
    }

    public var needsPostStopRefinement: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _skippedLiveFrameCount > 0
    }

    public func collectedSamples() -> [RawTrackSample] {
        lock.lock()
        defer { lock.unlock() }
        return samples
    }

    public func snapshotMetrics() -> LiveHUDMetrics {
        lock.lock()
        defer { lock.unlock() }
        return _latestMetrics
    }

    /// Submits a frame to the single-in-flight inference gate without blocking the caller.
    public func submitFrame(pixelBuffer: CVPixelBuffer, timestampSec: Double) {
        lock.lock()
        if isBusy {
            _skippedLiveFrameCount += 1
            _latestMetrics = LiveHUDMetrics(
                latestVelocityMps: _latestMetrics.latestVelocityMps,
                repCount: _latestMetrics.repCount,
                skippedLiveFrameCount: _skippedLiveFrameCount,
                needsPostStopRefinement: true
            )
            let updated = _latestMetrics
            let callback = _onHUDUpdate
            lock.unlock()
            callback?(updated)
            return
        }
        isBusy = true
        let activeGeneration = generation
        lock.unlock()

        let wrapped = SendablePixelBuffer(pixelBuffer)
        inferenceQueue.async { [weak self] in
            guard let self else { return }
            let detection = self.tracker.process(pixelBuffer: wrapped.pixelBuffer, timestampSec: timestampSec)

            self.lock.lock()
            guard self.generation == activeGeneration else {
                // `reset()` happened while this frame was in flight; release busy flag without committing stale data.
                self.isBusy = false
                let waiters = self.idleContinuations
                self.idleContinuations.removeAll()
                self.lock.unlock()
                for waiter in waiters {
                    waiter.resume()
                }
                return
            }

            self._processedFrameCount += 1
            if let detection {
                self.samples.append(detection)
            }
            let currentSamples = self.samples
            let skipped = self._skippedLiveFrameCount
            let shouldRecompute = timestampSec - self.lastHUDRecomputeTimestampSec >= self.hudRecomputeIntervalSec
            if shouldRecompute {
                self.lastHUDRecomputeTimestampSec = timestampSec
            }
            let previousMetrics = self._latestMetrics
            self.lock.unlock()

            let metrics: LiveHUDMetrics
            if shouldRecompute {
                metrics = self.computeLiveMetrics(from: currentSamples, skippedCount: skipped)
            } else {
                metrics = LiveHUDMetrics(
                    latestVelocityMps: previousMetrics.latestVelocityMps,
                    repCount: previousMetrics.repCount,
                    skippedLiveFrameCount: skipped,
                    needsPostStopRefinement: skipped > 0
                )
            }

            self.lock.lock()
            if self.generation == activeGeneration {
                self._latestMetrics = metrics
            }
            let callback = self._onHUDUpdate
            self.isBusy = false
            let waiters = self.idleContinuations
            self.idleContinuations.removeAll()
            self.lock.unlock()

            for waiter in waiters {
                waiter.resume()
            }
            callback?(metrics)
        }
    }

    /// Suspends until any currently in-flight inference finishes.
    public func waitUntilIdle() async {
        await withCheckedContinuation { continuation in
            enqueueIdleWaiter(continuation)
        }
    }

    private func enqueueIdleWaiter(_ continuation: CheckedContinuation<Void, Never>) {
        lock.lock()
        if !isBusy {
            lock.unlock()
            continuation.resume()
        } else {
            idleContinuations.append(continuation)
            lock.unlock()
        }
    }

    public func reset() {
        tracker.reset()
        lock.lock()
        generation &+= 1
        samples.removeAll()
        lastHUDRecomputeTimestampSec = -.infinity
        _processedFrameCount = 0
        _skippedLiveFrameCount = 0
        _latestMetrics = LiveHUDMetrics(
            latestVelocityMps: 0.0,
            repCount: 0,
            skippedLiveFrameCount: 0,
            needsPostStopRefinement: false
        )
        lock.unlock()
    }

    private func computeLiveMetrics(from rawSamples: [RawTrackSample], skippedCount: Int) -> LiveHUDMetrics {
        guard rawSamples.count >= 5 else {
            return LiveHUDMetrics(
                latestVelocityMps: 0.0,
                repCount: 0,
                skippedLiveFrameCount: skippedCount,
                needsPostStopRefinement: skippedCount > 0
            )
        }

        let metric = ScaleCalibrator.convertToMetric(
            samples: rawSamples,
            metersPerPixel: metersPerPixel,
            frameHeightPx: frameHeightPx
        )
        let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: smoothingWindow)
        let reps = RepSegmenter.segment(samples: velocities, profile: profile)
        let latestVy = max(0.0, velocities.last?.vyMps ?? 0.0)

        return LiveHUDMetrics(
            latestVelocityMps: latestVy,
            repCount: reps.count,
            skippedLiveFrameCount: skippedCount,
            needsPostStopRefinement: skippedCount > 0
        )
    }
}
