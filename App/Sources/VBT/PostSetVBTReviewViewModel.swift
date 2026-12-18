import Foundation
import Observation
import Persistence
import TrainingCore
import VBTCamera
import VBTMath

@MainActor
@Observable
public final class PostSetVBTReviewViewModel {
    public private(set) var recording: VBTSetRecording
    public private(set) var reps: [VBTRep]
    public var trackingMode: JumpTrackingMode
    public var touchdownSec: Double?
    public var takeoffSec: Double?
    public var landingSec: Double?
    public private(set) var isRecalibrating: Bool = false
    public var errorMessage: String?

    private let vbtRecordingRepository: any VBTRecordingRepository
    private let clipStorageManager: ClipStorageManager

    public init(
        recording: VBTSetRecording,
        reps: [VBTRep],
        vbtRecordingRepository: any VBTRecordingRepository,
        clipStorageManager: ClipStorageManager
    ) {
        self.recording = recording
        self.reps = reps.sorted { $0.repNumber < $1.repNumber }
        self.trackingMode = recording.vbtProfile == .jump ? .jumpHeight : .velocity
        self.vbtRecordingRepository = vbtRecordingRepository
        self.clipStorageManager = clipStorageManager
    }

    public var videoURL: URL? {
        guard let relative = recording.videoLocalPath else { return nil }
        return try? clipStorageManager.videoURL(relativePath: relative)
    }

    public var includedJumpReps: [VBTRep] {
        reps.filter { !$0.isExcluded && ($0.flightTimeMs ?? 0) > 0 }
    }

    public var bestJumpRep: VBTRep? {
        includedJumpReps.max { ($0.jumpHeightCm ?? 0) < ($1.jumpHeightCm ?? 0) }
    }

    public var hasJumpTimestamps: Bool {
        touchdownSec != nil || takeoffSec != nil || landingSec != nil
    }

    public var canSaveDraftJump: Bool {
        guard let t = takeoffSec, let l = landingSec else { return false }
        return t.isFinite && l.isFinite && l > t
    }

    public var draftJumpMetrics: JumpMetrics? {
        guard let t = takeoffSec, let l = landingSec, t.isFinite, l.isFinite, l > t else { return nil }
        let contactSec = touchdownSec.flatMap { td in (td.isFinite && t > td) ? (t - td) : nil }
        return JumpHeightMath.metrics(flightTimeSeconds: l - t, groundContactSeconds: contactSec)
    }

    public func clearJumpTimestamps() {
        touchdownSec = nil
        takeoffSec = nil
        landingSec = nil
    }

    public func saveDraftJump() async {
        guard let t = takeoffSec, let l = landingSec, l > t else { return }
        await recordJumpRep(takeoffSec: t, landingSec: l, touchdownSec: touchdownSec)
    }

    public func jumpMetrics(for rep: VBTRep) -> JumpMetrics? {
        guard let flightMs = rep.flightTimeMs, flightMs > 0 else { return nil }
        let contactSec = rep.groundContactTimeMs.flatMap { $0 > 0 ? $0 / 1000.0 : nil }
        return JumpHeightMath.metrics(
            flightTimeSeconds: flightMs / 1000.0,
            groundContactSeconds: contactSec
        )
    }

    public func recordJumpRep(takeoffSec: Double, landingSec: Double, touchdownSec: Double? = nil) async {
        guard takeoffSec.isFinite, landingSec.isFinite, landingSec > takeoffSec else {
            errorMessage = "Landing timestamp must be after takeoff timestamp."
            return
        }

        let flightTimeSec = landingSec - takeoffSec
        let groundContactSec: Double? = touchdownSec.flatMap { td in
            (td.isFinite && takeoffSec > td) ? (takeoffSec - td) : nil
        }
        let metrics = JumpHeightMath.metrics(
            flightTimeSeconds: flightTimeSec,
            groundContactSeconds: groundContactSec
        )

        let nextRepNumber = (reps.map(\.repNumber).max() ?? 0) + 1
        let startSec = groundContactSec != nil ? (touchdownSec ?? takeoffSec) : takeoffSec
        let newRep = VBTRep(
            vbtSetRecordingId: recording.id,
            repNumber: nextRepNumber,
            startTimestampSec: startSec,
            peakTimestampSec: (takeoffSec + landingSec) * 0.5,
            endTimestampSec: landingSec,
            meanVelocityMps: metrics.takeoffVelocityMps,
            peakVelocityMps: metrics.takeoffVelocityMps,
            romCm: metrics.jumpHeightCm,
            concentricDurationMs: Int((flightTimeSec * 1000.0).rounded()),
            eccentricDurationMs: Int(((groundContactSec ?? 0) * 1000.0).rounded()),
            barPath: [],
            isExcluded: false,
            flightTimeMs: flightTimeSec * 1000.0,
            jumpHeightCm: metrics.jumpHeightCm,
            groundContactTimeMs: groundContactSec.map { $0 * 1000.0 }
        )

        var updatedReps = reps
        updatedReps.append(newRep)
        var updatedRecording = recording
        updatedRecording.updatedAt = Date()

        do {
            try await vbtRecordingRepository.saveRecording(updatedRecording, reps: updatedReps)
            self.recording = updatedRecording
            self.reps = updatedReps.sorted { $0.repNumber < $1.repNumber }
            self.errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func toggleRepExcluded(repId: UUID) async {
        guard let idx = reps.firstIndex(where: { $0.id == repId }) else { return }
        let nextExcluded = !reps[idx].isExcluded
        do {
            let updatedRecording = try await vbtRecordingRepository.toggleRepExcluded(
                repId: repId,
                isExcluded: nextExcluded
            )
            reps[idx].isExcluded = nextExcluded
            recording = updatedRecording
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func toggleKeepVideoForever() async {
        let nextKeep = !recording.keepVideoForever
        do {
            try await vbtRecordingRepository.setKeepVideoForever(
                recordingId: recording.id,
                keep: nextKeep
            )
            recording.keepVideoForever = nextKeep
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Recomputes full-set metrics and rep bar paths from `raw_trajectory.json` using a new
    /// plate diameter (works even after the `.mp4` clip has been pruned!).
    public func recalibratePlateDiameter(newDiameterMm: Double, frameHeightPx: Double = 1920.0) async {
        guard newDiameterMm.isFinite, newDiameterMm > 0,
              let trajectoryPath = recording.rawTrajectoryPath else {
            errorMessage = "Raw trajectory data is unavailable for recalibration."
            return
        }

        isRecalibrating = true
        defer { isRecalibrating = false }

        do {
            let rawSamples = try clipStorageManager.loadTrajectory(relativePath: trajectoryPath)
            guard !rawSamples.isEmpty else {
                errorMessage = "Raw trajectory is empty."
                return
            }

            let currentMpp = inferCurrentMetersPerPixel(
                rawSamples: rawSamples,
                frameHeightPx: frameHeightPx
            )
            let oldDiameterMm = recording.calibrationValueMm ?? 450.0
            let scaledMpp = currentMpp * (newDiameterMm / max(1.0, oldDiameterMm))

            let refined = OfflineVideoRefiner.refineSamples(
                rawSamples: rawSamples,
                metersPerPixel: scaledMpp,
                frameHeightPx: frameHeightPx,
                profile: mapSegmentationProfile(recording.vbtProfile),
                smoothingWindow: TrajectorySmoother.recommendedWindow(fps: recording.fps)
            )

            let updatedReps: [VBTRep] = refined.reps.map { rep in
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
                    barPath: rep.barPath.map { BarPathPoint(xMeters: $0.xMeters, yMeters: $0.yMeters) },
                    isExcluded: false
                )
            }

            var updatedRecording = recording
            updatedRecording.calibrationMethod = .plateDiameter
            updatedRecording.calibrationValueMm = newDiameterMm
            updatedRecording.meanVelocityMps = refined.summary?.meanVelocityMps
            updatedRecording.peakVelocityMps = refined.summary?.peakVelocityMps
            updatedRecording.velocityLossPct = refined.summary?.velocityLossPct
            updatedRecording.meanRomCm = refined.summary?.meanRomCm
            updatedRecording.updatedAt = Date()

            try await vbtRecordingRepository.saveRecording(updatedRecording, reps: updatedReps)
            self.recording = updatedRecording
            self.reps = updatedReps
            self.errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func inferCurrentMetersPerPixel(rawSamples: [RawTrackSample], frameHeightPx: Double) -> Double {
        let minY = rawSamples.map(\.yPx).min() ?? 0
        let maxY = rawSamples.map(\.yPx).max() ?? 0
        let pixelRom = maxY - minY
        if pixelRom > 1.0, let currentMeanRomCm = recording.meanRomCm, currentMeanRomCm > 0 {
            return (currentMeanRomCm / 100.0) / pixelRom
        }
        return (recording.calibrationValueMm ?? 450.0) / 1000.0 / 225.0
    }

    private func mapSegmentationProfile(_ profile: VBTProfile) -> SegmentationProfile {
        switch profile {
        case .standardStrength, .none: .standardStrength
        case .olympicPull: .olympicPull
        case .jump: .jump
        }
    }
}
