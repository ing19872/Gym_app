@preconcurrency import AVFoundation
import CoreVideo
import Foundation
import VBTMath

public struct RefinementResult: Equatable, Sendable {
    public let rawSamples: [RawTrackSample]
    public let reps: [SegmentedRep]
    public let summary: SetMetricsSummary?

    public init(
        rawSamples: [RawTrackSample],
        reps: [SegmentedRep],
        summary: SetMetricsSummary?
    ) {
        self.rawSamples = rawSamples
        self.reps = reps
        self.summary = summary
    }
}

public enum OfflineVideoRefinerError: Error, Equatable, Sendable {
    case noVideoTrack
    case readerFailed(String)
}

/// Full-rate post-set video refiner.
///
/// Reads every recorded 60/120 fps frame sequentially via `AVAssetReader` (with zero dropped frames)
/// so sets recorded on older chips such as iPhone 11 achieve the same full-rate precision as live 120 fps.
public enum OfflineVideoRefiner: Sendable {
    /// Pure sample-to-metrics refinement helper (also used directly in unit tests).
    public static func refineSamples(
        rawSamples: [RawTrackSample],
        metersPerPixel: Double,
        frameHeightPx: Double,
        profile: SegmentationProfile,
        smoothingWindow: Int = 15,
        minRomMeters: Double = 0.15
    ) -> RefinementResult {
        let metric = ScaleCalibrator.convertToMetric(
            samples: rawSamples,
            metersPerPixel: metersPerPixel,
            frameHeightPx: frameHeightPx
        )
        let velocities = VelocityCalculator.computeVelocity(from: metric, smoothingWindow: smoothingWindow)
        let reps = RepSegmenter.segment(samples: velocities, profile: profile, minRomMeters: minRomMeters)
        let summary = SetMetricsAggregator.summarize(reps: reps, excludedRepNumbers: [])
        return RefinementResult(rawSamples: rawSamples, reps: reps, summary: summary)
    }

    /// Decodes every video frame at `videoURL`, runs `tracker` sequentially, and segments full-rate reps.
    public static func refine(
        videoURL: URL,
        tracker: any TargetTracker,
        metersPerPixel: Double,
        frameHeightPx: Double,
        profile: SegmentationProfile,
        smoothingWindow: Int = 15,
        minRomMeters: Double = 0.15
    ) async throws -> RefinementResult {
        let asset = AVURLAsset(url: videoURL)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = tracks.first else {
            throw OfflineVideoRefinerError.noVideoTrack
        }

        let reader = try AVAssetReader(asset: asset)
        let outputSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        let trackOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: outputSettings)
        trackOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(trackOutput) else {
            throw OfflineVideoRefinerError.readerFailed("Cannot add AVAssetReaderTrackOutput")
        }
        reader.add(trackOutput)

        guard reader.startReading() else {
            throw OfflineVideoRefinerError.readerFailed(reader.error?.localizedDescription ?? "Failed to start AVAssetReader")
        }

        tracker.reset()
        var rawSamples: [RawTrackSample] = []

        while reader.status == .reading {
            autoreleasepool {
                if let sampleBuffer = trackOutput.copyNextSampleBuffer(),
                   let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
                    let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                    let timestampSec = CMTimeGetSeconds(pts)
                    if let sample = tracker.process(pixelBuffer: pixelBuffer, timestampSec: timestampSec) {
                        rawSamples.append(sample)
                    }
                }
            }
        }

        if reader.status == .failed {
            throw OfflineVideoRefinerError.readerFailed(reader.error?.localizedDescription ?? "AVAssetReader failed")
        }

        return refineSamples(
            rawSamples: rawSamples,
            metersPerPixel: metersPerPixel,
            frameHeightPx: frameHeightPx,
            profile: profile,
            smoothingWindow: smoothingWindow,
            minRomMeters: minRomMeters
        )
    }
}
