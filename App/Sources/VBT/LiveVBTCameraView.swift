import AVFoundation
import Persistence
import SwiftUI
import TrainingCore
import VBTCamera

public struct LiveVBTCameraView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: LiveVBTCameraViewModel

    private let onSaved: @MainActor (VBTSetRecording) -> Void

    public init(
        loggedSet: LoggedSet,
        exercise: Exercise,
        vbtRecordingRepository: any VBTRecordingRepository,
        userRepository: any UserRepository,
        clipStorageManager: ClipStorageManager,
        onSaved: @escaping @MainActor (VBTSetRecording) -> Void
    ) {
        self._viewModel = State(
            initialValue: LiveVBTCameraViewModel(
                loggedSet: loggedSet,
                exercise: exercise,
                vbtRecordingRepository: vbtRecordingRepository,
                userRepository: userRepository,
                clipStorageManager: clipStorageManager
            )
        )
        self.onSaved = onSaved
    }

    public var body: some View {
        ZStack {
            CameraPreviewView(session: viewModel.captureEngine.session)
                .ignoresSafeArea()
                .overlay(Color.black.opacity(0.28))

            VStack(spacing: 16) {
                topStatusBar
                Spacer()
                velocityReadout
                Spacer()
                bottomControls
            }
            .padding()

            if let count = viewModel.countdownRemaining {
                Text("\(count)")
                    .font(.system(size: 120, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(radius: 12)
            }

            if viewModel.isRefining {
                ProgressView("Refining full-rate velocity…")
                    .padding(20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { viewModel.startCameraAndSensors() }
        .onDisappear { viewModel.stopCameraAndSensors() }
        .sheet(item: $viewModel.reviewTarget) { reviewVM in
            PostSetVBTReviewView(viewModel: reviewVM) {
                onSaved(reviewVM.recording)
                dismiss()
            }
        }
    }

    private var topStatusBar: some View {
        VStack(spacing: 8) {
            HStack {
                Button("Close") { dismiss() }
                    .buttonStyle(.bordered)
                    .tint(.white)

                Spacer()

                VStack(spacing: 2) {
                    Text(viewModel.exercise.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text("Set \(viewModel.loggedSet.setNumber)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Calibrate") {
                    Task { await viewModel.runCalibration() }
                }
                .buttonStyle(.bordered)
                .tint(.white)
            }

            HStack(spacing: 8) {
                Label("LOCKED", systemImage: "circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule())

                Label(
                    viewModel.stabilityState.isLevel ? "Level ✓" : String(format: "%.1f°", viewModel.stabilityState.tiltDegrees),
                    systemImage: viewModel.stabilityState.isLevel ? "level" : "exclamationmark.triangle"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(viewModel.stabilityState.isLevel ? .green : .yellow)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())

                Picker("FPS", selection: $viewModel.targetFPS) {
                    Text("60 fps").tag(60)
                    Text("120 fps").tag(120)
                }
                .pickerStyle(.segmented)
                .frame(width: 130)

                if viewModel.exercise.isUnilateral {
                    Picker("Side", selection: $viewModel.selectedLimbSide) {
                        Text("L").tag(LimbSide.left)
                        Text("R").tag(LimbSide.right)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 84)
                }
            }
        }
    }

    private var velocityReadout: some View {
        VStack(spacing: 8) {
            Text(String(format: "%.2f", viewModel.hudMetrics.latestVelocityMps))
                .font(.system(size: 80, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .minimumScaleFactor(0.7)

            Text("m/s MEAN VELOCITY")
                .font(.caption.weight(.semibold))
                .tracking(1.4)
                .foregroundStyle(.white.opacity(0.8))

            HStack(spacing: 24) {
                VStack {
                    Text(String(format: "%.2f m/s", viewModel.peakVelocityMps))
                        .font(.title3.monospacedDigit().weight(.bold))
                    Text("Peak")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                VStack {
                    Text("\(viewModel.hudMetrics.repCount)")
                        .font(.title3.monospacedDigit().weight(.bold))
                    Text("Reps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 6)
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 28)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }

    private var bottomControls: some View {
        HStack(spacing: 16) {
            Toggle("3s Delay", isOn: $viewModel.startDelayEnabled)
                .toggleStyle(.button)
                .tint(.secondary)

            Button {
                viewModel.toggleRecording()
            } label: {
                Text(viewModel.isRecording ? "Stop & Save Set" : "Start Set")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(viewModel.isRecording ? .red : .green)
        }
    }
}

extension PostSetVBTReviewViewModel: Identifiable {}

private struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        uiView.previewLayer.session = session
    }

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
