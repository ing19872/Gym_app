import AVFoundation
import Foundation
import Observation
import os
import Persistence
import TrainingCore
import UIKit
import VBTCamera
import VBTMath

@MainActor
@Observable
public final class LiveVBTCameraViewModel {
    public let loggedSet: LoggedSet
    public let exercise: Exercise

    public var selectedLimbSide: LimbSide
    public var targetFPS: Int = 60
    public var startDelayEnabled: Bool = true
    public var countdownRemaining: Int?
    public private(set) var isRecording: Bool = false {
        didSet {
            let latest = isRecording
            recordingFlagLock.withLock { $0 = latest }
        }
    }
    public private(set) var isRefining: Bool = false
    public private(set) var stabilityState = StabilityState(isLevel: true, tiltDegrees: 0, tripodMovedWarning: false)
    public private(set) var hudMetrics = LiveHUDMetrics(
        latestVelocityMps: 0,
        repCount: 0,
        skippedLiveFrameCount: 0,
        needsPostStopRefinement: false
    )
    public private(set) var peakVelocityMps: Double = 0
    public private(set) var calibrationResult: CalibrationResult
    public var reviewTarget: PostSetVBTReviewViewModel?
    public var errorMessage: String?

    public let captureEngine: UnifiedCaptureEngine

    private let vbtRecordingRepository: any VBTRecordingRepository
    private let userRepository: any UserRepository
    private let clipStorageManager: ClipStorageManager
    private let stabilityMonitor = TripodStabilityMonitor()
    private let recordingFlagLock = OSAllocatedUnfairLock(initialState: false)
    private let tracker: any TargetTracker
    private var liveProcessor: LiveSessionProcessor
    private var activeRecordingId = UUID()
    private var activeVideoRelativePath: String?
    private var countdownTask: Task<Void, Never>?

    public init(
        loggedSet: LoggedSet,
        exercise: Exercise,
        vbtRecordingRepository: any VBTRecordingRepository,
        userRepository: any UserRepository,
        clipStorageManager: ClipStorageManager
    ) {
        self.loggedSet = loggedSet
        self.exercise = exercise
        self.vbtRecordingRepository = vbtRecordingRepository
        self.userRepository = userRepository
        self.clipStorageManager = clipStorageManager
        self.selectedLimbSide = exercise.isUnilateral ? .left : .bilateral
        self.captureEngine = UnifiedCaptureEngine(
            configuration: CaptureConfiguration(targetFPS: 60, startDelaySeconds: 3, lockFocusAndExposure: true)
        )

        // Default scale (0.002 m/px ≈ 450 mm plate @ 225 px) until user runs LiDAR or plate calibration.
        let initialTrackingMode = Self.mapTrackingMode(exercise.defaultVbtMode)
        self.calibrationResult = CalibrationResult(
            metersPerPixel: 0.002,
            method: initialTrackingMode == .barbellPlate ? .plateDiameter : .referenceLength,
            calibrationValueMm: initialTrackingMode == .barbellPlate ? 450.0 : nil
        )

        let coreML = CoreMLEquipmentTracker()
        let selectedTracker: any TargetTracker = coreML.isModelAvailable
            ? coreML
            : VisionPoseWristTracker(limbSide: exercise.isUnilateral ? .left : .bilateral)
        self.tracker = selectedTracker

        let profile = Self.mapProfile(exercise.vbtProfile)
        self.liveProcessor = LiveSessionProcessor(
            tracker: selectedTracker,
            metersPerPixel: 0.002,
            frameHeightPx: 1920,
            profile: profile,
            smoothingWindow: TrajectorySmoother.recommendedWindow(fps: 60)
        )
    }

    public func startCameraAndSensors() {
        do {
            try captureEngine.configureSession()
            let processor = self.liveProcessor
            captureEngine.onVideoFrame = { sampleBuffer in
                guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
                let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                processor.submitFrame(pixelBuffer: pixelBuffer, timestampSec: CMTimeGetSeconds(pts))
            }
            liveProcessor.onHUDUpdate = { [weak self] metrics in
                Task { @MainActor in
                    self?.hudMetrics = metrics
                    self?.peakVelocityMps = max(self?.peakVelocityMps ?? 0, metrics.latestVelocityMps)
                }
            }
            captureEngine.startSession()
        } catch {
            errorMessage = "Camera unavailable: \(error.localizedDescription)"
        }

        let recordingLock = self.recordingFlagLock
        stabilityMonitor.startMonitoring(
            isRecordingProvider: {
                recordingLock.withLock { $0 }
            },
            onUpdate: { [weak self] state in
                Task { @MainActor in
                    self?.stabilityState = state
                }
            }
        )
    }

    public func stopCameraAndSensors() {
        countdownTask?.cancel()
        stabilityMonitor.stopMonitoring()
        captureEngine.stopSession()
    }

    public func runCalibration() async {
        let user = try? await userRepository.fetchDefaultUser()
        let method = CalibrationStrategyResolver.recommendedMethod(
            trackingMode: Self.mapTrackingMode(exercise.defaultVbtMode),
            supportsLiDAR: OneShotLiDARCalibrator.isSupported,
            userHeightCm: user?.heightCm
        )
        guard method == .lidarOneshot else {
            // Non-LiDAR plate / reference calibration uses the active preset or frame scale.
            return
        }

        // Release AVCaptureSession briefly for one-shot ARKit LiDAR depth capture, then resume.
        captureEngine.stopSession()
        do {
            let result = try await OneShotLiDARCalibrator.calibrate()
            self.calibrationResult = result
            rebuildLiveProcessor()
        } catch {
            errorMessage = "LiDAR calibration failed: \(error.localizedDescription)"
        }
        captureEngine.startSession()
    }

    public func toggleRecording() {
        if isRecording {
            Task { await stopAndSaveSet() }
        } else if countdownTask != nil {
            countdownTask?.cancel()
            countdownTask = nil
            countdownRemaining = nil
        } else {
            beginRecordingWithOptionalDelay()
        }
    }

    private func beginRecordingWithOptionalDelay() {
        guard startDelayEnabled else {
            startRecordingNow()
            return
        }
        countdownRemaining = 3
        countdownTask = Task {
            for tick in stride(from: 3, through: 1, by: -1) {
                countdownRemaining = tick
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            countdownRemaining = nil
            countdownTask = nil
            startRecordingNow()
        }
    }

    private func startRecordingNow() {
        stabilityMonitor.resetWarning()
        liveProcessor.reset()
        peakVelocityMps = 0
        activeRecordingId = UUID()

        do {
            let relPath = try clipStorageManager.allocateVideoRelativePath(recordingId: activeRecordingId)
            let url = try clipStorageManager.videoURL(relativePath: relPath)
            try captureEngine.startRecording(to: url)
            activeVideoRelativePath = relPath
            isRecording = true
        } catch {
            errorMessage = "Could not start recording: \(error.localizedDescription)"
        }
    }

    private func stopAndSaveSet() async {
        isRecording = false
        isRefining = true
        defer { isRefining = false }

        do {
            let videoURL = try await captureEngine.stopRecording()
            await liveProcessor.waitUntilIdle()

            let profile = Self.mapProfile(exercise.vbtProfile)
            let window = TrajectorySmoother.recommendedWindow(fps: targetFPS)

            let refined: RefinementResult
            if liveProcessor.needsPostStopRefinement {
                refined = try await OfflineVideoRefiner.refine(
                    videoURL: videoURL,
                    tracker: tracker,
                    metersPerPixel: calibrationResult.metersPerPixel,
                    frameHeightPx: 1920,
                    profile: profile,
                    smoothingWindow: window
                )
            } else {
                refined = OfflineVideoRefiner.refineSamples(
                    rawSamples: liveProcessor.collectedSamples(),
                    metersPerPixel: calibrationResult.metersPerPixel,
                    frameHeightPx: 1920,
                    profile: profile,
                    smoothingWindow: window
                )
            }

            let trajPath = try clipStorageManager.saveTrajectory(refined.rawSamples, recordingId: activeRecordingId)
            let recording = VBTSetRecording(
                id: activeRecordingId,
                loggedSetId: loggedSet.id,
                limbSide: selectedLimbSide,
                trackingMode: Self.mapTrackingMode(exercise.defaultVbtMode),
                vbtProfile: exercise.vbtProfile,
                calibrationMethod: calibrationResult.method,
                calibrationValueMm: calibrationResult.calibrationValueMm,
                fps: targetFPS,
                videoLocalPath: activeVideoRelativePath,
                rawTrajectoryPath: trajPath,
                meanVelocityMps: refined.summary?.meanVelocityMps,
                peakVelocityMps: refined.summary?.peakVelocityMps,
                velocityLossPct: refined.summary?.velocityLossPct,
                meanRomCm: refined.summary?.meanRomCm,
                tripodMovedWarning: stabilityState.tripodMovedWarning,
                trackingStatus: refined.reps.isEmpty ? .partial : .ok,
                deviceModel: UIDevice.current.model
            )

            let reps = refined.reps.map { rep in
                VBTRep(
                    vbtSetRecordingId: recording.id,
                    repNumber: rep.repNumber,
                    startTimestampSec: rep.startTimestampSec,
                    peakTimestampSec: rep.peakTimestampSec,
                    endTimestampSec: rep.endTimestampSec,
                    meanVelocityMps: rep.meanVelocityMps,
                    peakVelocityMps: rep.peakVelocityMps,
                    romCm: rep.romCm,
                    concentricDurationMs: rep.concentricDurationMs,
                    eccentricDurationMs: rep.eccentricDurationMs,
                    barPath: rep.barPath.map { BarPathPoint(xMeters: $0.xMeters, yMeters: $0.yMeters) }
                )
            }

            try await vbtRecordingRepository.saveRecording(recording, reps: reps)
            reviewTarget = PostSetVBTReviewViewModel(
                recording: recording,
                reps: reps,
                vbtRecordingRepository: vbtRecordingRepository,
                clipStorageManager: clipStorageManager
            )
        } catch {
            errorMessage = "Save failed: \(error.localizedDescription)"
        }
    }

    private func rebuildLiveProcessor() {
        liveProcessor = LiveSessionProcessor(
            tracker: tracker,
            metersPerPixel: calibrationResult.metersPerPixel,
            frameHeightPx: 1920,
            profile: Self.mapProfile(exercise.vbtProfile),
            smoothingWindow: TrajectorySmoother.recommendedWindow(fps: targetFPS)
        )
    }

    private static func mapTrackingMode(_ mode: VBTMode) -> TrackingMode {
        switch mode {
        case .barbellPlate: .barbellPlate
        case .dumbbellPose: .dumbbellPose
        case .none: .manualObject
        }
    }

    private static func mapProfile(_ profile: VBTProfile) -> SegmentationProfile {
        switch profile {
        case .standardStrength, .none: .standardStrength
        case .olympicPull: .olympicPull
        case .jump: .jump
        }
    }
}
