import Foundation
import Persistence
import SwiftUI
import TrainingCore
import VBTCamera

/// Bridges `Persistence.VBTRecordingRepository` to `VBTCamera.ClipMetadataStore` without
/// coupling `VBTCamera` to GRDB.
public struct VBTRepositoryClipStoreAdapter: ClipMetadataStore, Sendable {
    private let repository: any VBTRecordingRepository

    public init(repository: any VBTRecordingRepository) {
        self.repository = repository
    }

    public func fetchUnstarredRecordingsWithVideoOrderedOldestFirst() async throws -> [VBTSetRecording] {
        try await repository.fetchUnstarredRecordingsWithVideoOrderedOldestFirst()
    }

    public func markVideoPruned(recordingId: UUID, prunedAt: Date) async throws {
        try await repository.markVideoPruned(recordingId: recordingId, prunedAt: prunedAt)
    }
}

/// Live implementation of `VBTLauncher` connecting the Active Workout Logger to the
/// portrait VBT camera HUD and post-set review sheet.
@MainActor
public struct LiveVBTLauncher: VBTLauncher {
    private let vbtRecordingRepository: any VBTRecordingRepository
    private let userRepository: any UserRepository
    private let clipStorageManager: ClipStorageManager

    public init(
        vbtRecordingRepository: any VBTRecordingRepository,
        userRepository: any UserRepository,
        clipStorageManager: ClipStorageManager
    ) {
        self.vbtRecordingRepository = vbtRecordingRepository
        self.userRepository = userRepository
        self.clipStorageManager = clipStorageManager
    }

    public func makeCameraView(
        for set: LoggedSet,
        exercise: Exercise,
        onSaved: @escaping @MainActor (VBTSetRecording) -> Void
    ) -> AnyView {
        AnyView(
            LiveVBTCameraView(
                loggedSet: set,
                exercise: exercise,
                vbtRecordingRepository: vbtRecordingRepository,
                userRepository: userRepository,
                clipStorageManager: clipStorageManager,
                onSaved: onSaved
            )
        )
    }
}
