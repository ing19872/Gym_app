import Foundation
import GRDB
import TrainingCore

public struct SQLiteVBTRecordingRepository: VBTRecordingRepository, Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func saveRecording(_ recording: VBTSetRecording, reps: [VBTRep]) async throws {
        let now = Date()
        let nowString = ISO8601Codec.encode(now)
        try await database.dbWriter.write { db in
            var updatedRecording = recording
            updatedRecording.updatedAt = now
            try VBTSetRecordingRecord(from: updatedRecording).save(db)

            // Soft-delete stale reps from an earlier pass (e.g. live HUD pass superseded by 120fps refinement).
            let incomingRepIds = Set(reps.map { $0.id.uuidString })
            let existingReps = try VBTRepRecord
                .filter(Column("vbt_set_recording_id") == recording.id.uuidString)
                .filter(Column("deleted_at") == nil)
                .fetchAll(db)
            for var existing in existingReps where !incomingRepIds.contains(existing.id) {
                existing.deletedAt = nowString
                existing.updatedAt = nowString
                try existing.update(db)
            }

            for var rep in reps {
                rep.updatedAt = now
                try VBTRepRecord(from: rep).save(db)
            }
        }
    }

    public func toggleRepExcluded(repId: UUID, isExcluded: Bool) async throws -> VBTSetRecording {
        let now = Date()
        return try await database.dbWriter.write { db in
            guard var repRecord = try VBTRepRecord
                .filter(Column("id") == repId.uuidString)
                .filter(Column("deleted_at") == nil)
                .fetchOne(db) else {
                throw RepositoryError.notFound(entity: "VBTRep", id: repId)
            }

            repRecord.isExcluded = isExcluded
            repRecord.updatedAt = ISO8601Codec.encode(now)
            try repRecord.update(db)

            guard var parent = try VBTSetRecordingRecord
                .filter(Column("id") == repRecord.vbtSetRecordingId)
                .filter(Column("deleted_at") == nil)
                .fetchOne(db) else {
                throw RepositoryError.notFound(
                    entity: "VBTSetRecording",
                    id: try ISO8601Codec.decodeUUID(repRecord.vbtSetRecordingId, column: "vbt_set_recording_id")
                )
            }

            let includedReps = try VBTRepRecord
                .filter(Column("vbt_set_recording_id") == parent.id)
                .filter(Column("deleted_at") == nil)
                .filter(Column("is_excluded") == false)
                .order(Column("rep_number").asc)
                .fetchAll(db)

            if includedReps.isEmpty {
                parent.meanVelocityMps = nil
                parent.peakVelocityMps = nil
                parent.velocityLossPct = nil
                parent.meanRomCm = nil
            } else {
                let count = Double(includedReps.count)
                let meanVel = includedReps.reduce(0.0) { $0 + $1.meanVelocityMps } / count
                let peakVel = includedReps.map(\.peakVelocityMps).max()
                let meanRom = includedReps.reduce(0.0) { $0 + $1.romCm } / count

                let fastestMean = includedReps.map(\.meanVelocityMps).max() ?? 0.0
                let lastMean = max(0.0, includedReps.last?.meanVelocityMps ?? 0.0)
                let velocityLoss: Double = fastestMean > 0
                    ? min(100.0, max(0.0, ((fastestMean - lastMean) / fastestMean) * 100.0))
                    : 0.0

                parent.meanVelocityMps = meanVel
                parent.peakVelocityMps = peakVel
                parent.velocityLossPct = velocityLoss
                parent.meanRomCm = meanRom
            }

            parent.updatedAt = ISO8601Codec.encode(now)
            try parent.update(db)
            return try parent.toDomain()
        }
    }

    public func setKeepVideoForever(recordingId: UUID, keep: Bool) async throws {
        let now = Date()
        try await database.dbWriter.write { db in
            guard var record = try VBTSetRecordingRecord
                .filter(Column("id") == recordingId.uuidString)
                .filter(Column("deleted_at") == nil)
                .fetchOne(db) else {
                throw RepositoryError.notFound(entity: "VBTSetRecording", id: recordingId)
            }
            record.keepVideoForever = keep
            record.updatedAt = ISO8601Codec.encode(now)
            try record.update(db)
        }
    }

    public func fetchRecordings(for loggedSetId: UUID) async throws -> [VBTSetRecordingWithReps] {
        try await database.dbWriter.read { db in
            let recordings = try VBTSetRecordingRecord
                .filter(Column("logged_set_id") == loggedSetId.uuidString)
                .filter(Column("deleted_at") == nil)
                .order(Column("created_at").asc)
                .fetchAll(db)

            var results: [VBTSetRecordingWithReps] = []
            for rec in recordings {
                let repRecords = try VBTRepRecord
                    .filter(Column("vbt_set_recording_id") == rec.id)
                    .filter(Column("deleted_at") == nil)
                    .order(Column("rep_number").asc)
                    .fetchAll(db)
                results.append(
                    VBTSetRecordingWithReps(
                        recording: try rec.toDomain(),
                        reps: try repRecords.map { try $0.toDomain() }
                    )
                )
            }
            return results
        }
    }

    public func fetchUnstarredRecordingsWithVideoOrderedOldestFirst() async throws -> [VBTSetRecording] {
        try await database.dbWriter.read { db in
            let records = try VBTSetRecordingRecord
                .filter(Column("deleted_at") == nil)
                .filter(Column("keep_video_forever") == false)
                .filter(Column("video_local_path") != nil)
                .order(Column("created_at").asc)
                .fetchAll(db)
            return try records.map { try $0.toDomain() }
        }
    }

    public func markVideoPruned(recordingId: UUID, prunedAt: Date) async throws {
        let now = Date()
        try await database.dbWriter.write { db in
            guard var record = try VBTSetRecordingRecord
                .filter(Column("id") == recordingId.uuidString)
                .filter(Column("deleted_at") == nil)
                .fetchOne(db) else {
                throw RepositoryError.notFound(entity: "VBTSetRecording", id: recordingId)
            }
            record.videoLocalPath = nil
            record.videoPrunedAt = ISO8601Codec.encode(prunedAt)
            record.updatedAt = ISO8601Codec.encode(now)
            try record.update(db)
        }
    }
}
