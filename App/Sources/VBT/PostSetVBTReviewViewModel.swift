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
        self.vbtRecordingRepository = vbtRecordingRepository
        self.clipStorageManager = clipStorageManager
    }

    public var videoURL: URL? {
        guard let relative = recording.videoLocalPath else { return nil }
        return try? clipStorageManager.videoURL(relativePath: relative)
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
