import Foundation
import Testing
import TrainingCore
import VBTMath
@testable import VBTCamera

private actor MockClipMetadataStore: ClipMetadataStore {
    private var recordings: [UUID: VBTSetRecording]

    init(recordings: [VBTSetRecording]) {
        self.recordings = Dictionary(uniqueKeysWithValues: recordings.map { ($0.id, $0) })
    }

    func fetchUnstarredRecordingsWithVideoOrderedOldestFirst() async throws -> [VBTSetRecording] {
        recordings.values
            .filter { !$0.keepVideoForever && $0.videoLocalPath != nil && $0.deletedAt == nil }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func markVideoPruned(recordingId: UUID, prunedAt: Date) async throws {
        guard var rec = recordings[recordingId] else { return }
        rec.videoLocalPath = nil
        rec.videoPrunedAt = prunedAt
        rec.updatedAt = prunedAt
        recordings[recordingId] = rec
    }

    func recording(id: UUID) -> VBTSetRecording? {
        recordings[id]
    }
}

private func makeTempStorageDir() throws -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("VBTCameraStorageTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

private func writeDummyVideo(at root: URL, relativePath: String, byteCount: Int) throws -> URL {
    let url = root.appendingPathComponent(relativePath)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(repeating: 0xAA, count: byteCount).write(to: url)
    return url
}

private func makeRecording(
    id: UUID = UUID(),
    videoPath: String,
    trajectoryPath: String,
    keepVideoForever: Bool,
    createdAt: Date
) -> VBTSetRecording {
    VBTSetRecording(
        id: id,
        loggedSetId: UUID(),
        trackingMode: .barbellPlate,
        vbtProfile: .standardStrength,
        calibrationMethod: .plateDiameter,
        fps: 60,
        videoLocalPath: videoPath,
        keepVideoForever: keepVideoForever,
        rawTrajectoryPath: trajectoryPath,
        deviceModel: "iPhone 11",
        createdAt: createdAt,
        updatedAt: createdAt
    )
}

@Test func saveAndLoadTrajectoryRoundTrip() throws {
    let root = try makeTempStorageDir()
    defer { try? FileManager.default.removeItem(at: root) }

    let manager = ClipStorageManager(rootDirectory: root)
    let recordingId = UUID()
    let samples = [
        RawTrackSample(timestampSec: 0.0, xPx: 500, yPx: 900, confidence: 0.94),
        RawTrackSample(timestampSec: 0.016, xPx: 502, yPx: 880, confidence: 0.96)
    ]

    let relativePath = try manager.saveTrajectory(samples, recordingId: recordingId)
    #expect(!relativePath.hasPrefix("/"))

    let loaded = try manager.loadTrajectory(relativePath: relativePath)
    #expect(loaded == samples)
}

@Test func pruneDeletesOldUnstarredPreservesStarredAndKeepsAllTrajectories() async throws {
    let root = try makeTempStorageDir()
    defer { try? FileManager.default.removeItem(at: root) }

    let manager = ClipStorageManager(rootDirectory: root)
    let now = Date(timeIntervalSince1970: 1_760_000_000)

    let idOld = UUID()
    let idStarred = UUID()
    let idRecent = UUID()

    let videoOld = try writeDummyVideo(at: root, relativePath: "videos/\(idOld.uuidString).mov", byteCount: 400_000)
    let videoStarred = try writeDummyVideo(at: root, relativePath: "videos/\(idStarred.uuidString).mov", byteCount: 400_000)
    let videoRecent = try writeDummyVideo(at: root, relativePath: "videos/\(idRecent.uuidString).mov", byteCount: 400_000)

    let sampleSet = [RawTrackSample(timestampSec: 0.1, xPx: 510, yPx: 850, confidence: 0.9)]
    let trajOld = try manager.saveTrajectory(sampleSet, recordingId: idOld)
    let trajStarred = try manager.saveTrajectory(sampleSet, recordingId: idStarred)
    let trajRecent = try manager.saveTrajectory(sampleSet, recordingId: idRecent)

    let store = MockClipMetadataStore(recordings: [
        makeRecording(
            id: idOld,
            videoPath: "videos/\(idOld.uuidString).mov",
            trajectoryPath: trajOld,
            keepVideoForever: false,
            createdAt: now.addingTimeInterval(-40 * 86_400)
        ),
        makeRecording(
            id: idStarred,
            videoPath: "videos/\(idStarred.uuidString).mov",
            trajectoryPath: trajStarred,
            keepVideoForever: true,
            createdAt: now.addingTimeInterval(-10 * 86_400)
        ),
        makeRecording(
            id: idRecent,
            videoPath: "videos/\(idRecent.uuidString).mov",
            trajectoryPath: trajRecent,
            keepVideoForever: false,
            createdAt: now.addingTimeInterval(-2 * 86_400)
        )
    ])

    let report = try await manager.pruneIfNeeded(capMB: 1, maxAgeDays: 30, now: now, store: store)

    #expect(report.deletedRecordingIDs == [idOld])
    #expect(report.freedBytes == 400_000)
    #expect(!FileManager.default.fileExists(atPath: videoOld.path))
    #expect(FileManager.default.fileExists(atPath: videoStarred.path))
    #expect(FileManager.default.fileExists(atPath: videoRecent.path))

    let oldRow = await store.recording(id: idOld)
    #expect(oldRow?.videoLocalPath == nil)
    #expect(oldRow?.videoPrunedAt == now)

    // All 3 raw_trajectory.json files remain intact and readable.
    #expect(try manager.loadTrajectory(relativePath: trajOld) == sampleSet)
    #expect(try manager.loadTrajectory(relativePath: trajStarred) == sampleSet)
    #expect(try manager.loadTrajectory(relativePath: trajRecent) == sampleSet)
}

@Test func pruneEnforcesStorageCapByDeletingOldestUnstarredFirst() async throws {
    let root = try makeTempStorageDir()
    defer { try? FileManager.default.removeItem(at: root) }

    let manager = ClipStorageManager(rootDirectory: root)
    let now = Date(timeIntervalSince1970: 1_760_000_000)

    let idOldestUnstarred = UUID()
    let idMiddleStarred = UUID()
    let idNewestUnstarred = UUID()

    let v1 = try writeDummyVideo(at: root, relativePath: "videos/\(idOldestUnstarred.uuidString).mov", byteCount: 600_000)
    let v2 = try writeDummyVideo(at: root, relativePath: "videos/\(idMiddleStarred.uuidString).mov", byteCount: 600_000)
    let v3 = try writeDummyVideo(at: root, relativePath: "videos/\(idNewestUnstarred.uuidString).mov", byteCount: 600_000)

    let store = MockClipMetadataStore(recordings: [
        makeRecording(
            id: idOldestUnstarred,
            videoPath: "videos/\(idOldestUnstarred.uuidString).mov",
            trajectoryPath: "trajectories/\(idOldestUnstarred.uuidString).json",
            keepVideoForever: false,
            createdAt: now.addingTimeInterval(-3 * 86_400)
        ),
        makeRecording(
            id: idMiddleStarred,
            videoPath: "videos/\(idMiddleStarred.uuidString).mov",
            trajectoryPath: "trajectories/\(idMiddleStarred.uuidString).json",
            keepVideoForever: true,
            createdAt: now.addingTimeInterval(-2 * 86_400)
        ),
        makeRecording(
            id: idNewestUnstarred,
            videoPath: "videos/\(idNewestUnstarred.uuidString).mov",
            trajectoryPath: "trajectories/\(idNewestUnstarred.uuidString).json",
            keepVideoForever: false,
            createdAt: now.addingTimeInterval(-1 * 86_400)
        )
    ])

    // Total = 1.8 MB > 1 MB cap; deleting oldest unstarred leaves 1.2 MB (> 1 MB), so newest unstarred also pruned.
    let report = try await manager.pruneIfNeeded(capMB: 1, maxAgeDays: 30, now: now, store: store)

    #expect(report.deletedRecordingIDs == [idOldestUnstarred, idNewestUnstarred])
    #expect(!FileManager.default.fileExists(atPath: v1.path))
    #expect(FileManager.default.fileExists(atPath: v2.path))
    #expect(!FileManager.default.fileExists(atPath: v3.path))
    #expect(manager.totalVideoBytes() == 600_000)
}
