import SwiftUI
import TrainingCore

/// Seam between Plan 1's Active Workout Logger and Plan 2's Live Camera VBT HUD.
@MainActor
public protocol VBTLauncher: Sendable {
    func makeCameraView(
        for set: LoggedSet,
        exercise: Exercise,
        onSaved: @escaping @MainActor (VBTSetRecording) -> Void
    ) -> AnyView
}

@MainActor
public struct PlaceholderVBTLauncher: VBTLauncher {
    public init() {}

    public func makeCameraView(
        for set: LoggedSet,
        exercise: Exercise,
        onSaved: @escaping @MainActor (VBTSetRecording) -> Void
    ) -> AnyView {
        AnyView(
            ContentUnavailableView(
                "Camera VBT Coming in Plan 2",
                systemImage: "video.badge.waveform",
                description: Text("Live portrait speed tracking for \(exercise.name) (Set \(set.setNumber)) will plug in here.")
            )
            .padding()
        )
    }
}
