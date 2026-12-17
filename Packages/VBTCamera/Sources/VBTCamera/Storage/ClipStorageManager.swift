import Foundation
import TrainingCore
import VBTMath

/// Persistence seam conformed to by `SQLiteVBTRecordingRepository` in `App/` so `VBTCamera`
/// remains completely decoupled from GRDB.
public protocol ClipMetadataStore: Sendable {
    func fetchUnstarredRecordingsWithVideoOrderedOldestFirst() async throws -> [VBTSetRecording]
    func markVideoPruned(recordingId: UUID, prunedAt: Date) async throws
}

/// Summary returned after an auto-pruning pass.
public struct PruneReport: Equatable, Hashable, Sendable {
    public let deletedRecordingIDs: [UUID]
    public let freedBytes: Int64
    public let remainingVideoBytes: Int64

    public init(
        deletedRecordingIDs: [UUID],
        freedBytes: Int64,
        remainingVideoBytes: Int64
    ) {
        self.deletedRecordingIDs = deletedRecordingIDs
        self.freedBytes = freedBytes
        self.remainingVideoBytes = remainingVideoBytes
    }
}

public enum ClipStorageError: Error, Equatable, Sendable {
    case invalidRelativePath
}

/// Manages local VBT video clips and lightweight JSON raw-trajectory files, enforcing
/// automatic two-pass pruning (age limit first, then storage cap) while preserving starred videos
/// and keeping 100% of raw trajectories intact for historical velocity/bar-path charts.
public struct ClipStorageManager: Sendable {
    public let rootDirectory: URL

    private static let videoExtensions: Set<String> = ["mov", "mp4", "m4v"]

    public init(rootDirectory: URL) {
        self.rootDirectory = rootDirectory
    }

    public static func defaultDocumentsManager() -> ClipStorageManager {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return ClipStorageManager(
            rootDirectory: docs.appendingPathComponent("VBTClips", isDirectory: true)
        )
    }

    public func videoURL(relativePath: String) throws -> URL {
        try resolvedURL(relativePath: relativePath)
    }

    /// Allocates a relative path under `videos/<recordingId>.mp4` and ensures the directory exists.
    public func allocateVideoRelativePath(recordingId: UUID) throws -> String {
        let relative = "videos/\(recordingId.uuidString).mp4"
        let url = try resolvedURL(relativePath: relative)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        return relative
    }

    /// Saves raw pixel-space trajectory samples as JSON and returns the relative path.
    public func saveTrajectory(_ samples: [RawTrackSample], recordingId: UUID) throws -> String {
        let relative = "trajectories/\(recordingId.uuidString).json"
        let url = try resolvedURL(relativePath: relative)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(samples)
        try data.write(to: url, options: [.atomic])
        return relative
    }

    /// Loads previously saved raw trajectory samples from `relativePath`.
    public func loadTrajectory(relativePath: String) throws -> [RawTrackSample] {
        let url = try resolvedURL(relativePath: relativePath)
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([RawTrackSample].self, from: data)
    }

    /// Counts total bytes occupied by video files (`.mov`, `.mp4`, `.m4v`) under `rootDirectory`.
    /// Trajectory JSON files are excluded because they are never pruned.
    public func totalVideoBytes() -> Int64 {
        let fm = FileManager.default
        guard fm.fileExists(atPath: rootDirectory.path),
              let enumerator = fm.enumerator(
                  at: rootDirectory,
                  includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            let ext = fileURL.pathExtension.lowercased()
            guard Self.videoExtensions.contains(ext) else { continue }
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true,
                  let size = values.fileSize else {
                continue
            }
            total += Int64(size)
        }
        return total
    }

    /// Prunes unstarred video clips in two passes:
    /// 1. Delete unstarred clips older than `maxAgeDays`.
    /// 2. Delete oldest remaining unstarred clips until `totalVideoBytes() <= capMB * 1_048_576`.
    /// Starred clips (`keepVideoForever == true`) and all `raw_trajectory.json` files are preserved.
    public func pruneIfNeeded(
        capMB: Int,
        maxAgeDays: Int,
        now: Date = Date(),
        store: any ClipMetadataStore
    ) async throws -> PruneReport {
        let candidates = try await store.fetchUnstarredRecordingsWithVideoOrderedOldestFirst()
            .filter { !$0.keepVideoForever && $0.videoLocalPath != nil && $0.deletedAt == nil }

        let ageCutoff = now.addingTimeInterval(-Double(max(0, maxAgeDays)) * 86_400.0)
        let capBytes = Int64(max(0, capMB)) * 1_048_576

        var deletedIDs: [UUID] = []
        var freedBytes: Int64 = 0
        var prunedSet: Set<UUID> = []

        // Pass 1: Age-based pruning (oldest unstarred clips older than maxAgeDays).
        for recording in candidates where recording.createdAt < ageCutoff {
            let freed = try deleteVideo(for: recording)
            try await store.markVideoPruned(recordingId: recording.id, prunedAt: now)
            deletedIDs.append(recording.id)
            prunedSet.insert(recording.id)
            freedBytes += freed
        }

        // Pass 2: Storage-cap pruning (oldest remaining unstarred clips until <= capBytes).
        var currentBytes = totalVideoBytes()
        if currentBytes > capBytes {
            for recording in candidates where !prunedSet.contains(recording.id) {
                guard currentBytes > capBytes else { break }
                let freed = try deleteVideo(for: recording)
                try await store.markVideoPruned(recordingId: recording.id, prunedAt: now)
                deletedIDs.append(recording.id)
                prunedSet.insert(recording.id)
                freedBytes += freed
                currentBytes = max(0, currentBytes - freed)
            }
        }

        return PruneReport(
            deletedRecordingIDs: deletedIDs,
            freedBytes: freedBytes,
            remainingVideoBytes: totalVideoBytes()
        )
    }

    private func deleteVideo(for recording: VBTSetRecording) throws -> Int64 {
        guard let relativePath = recording.videoLocalPath else { return 0 }
        let url = try resolvedURL(relativePath: relativePath)
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return 0 }
        let size = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        try fm.removeItem(at: url)
        return size
    }

    private func resolvedURL(relativePath: String) throws -> URL {
        guard !relativePath.isEmpty, !relativePath.hasPrefix("/") else {
            throw ClipStorageError.invalidRelativePath
        }
        let rootResolved = rootDirectory.standardizedFileURL.resolvingSymlinksInPath()
        let candidate = rootResolved.appendingPathComponent(relativePath).standardizedFileURL.resolvingSymlinksInPath()
        let rootPrefix = rootResolved.path.hasSuffix("/") ? rootResolved.path : rootResolved.path + "/"
        guard candidate.path.hasPrefix(rootPrefix) else {
            throw ClipStorageError.invalidRelativePath
        }
        return candidate
    }
}
