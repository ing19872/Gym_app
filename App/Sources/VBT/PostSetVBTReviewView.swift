import AVKit
import SwiftUI
import TrainingCore

public struct PostSetVBTReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: PostSetVBTReviewViewModel
    @State private var player: AVPlayer?

    private let onDone: (() -> Void)?

    public init(viewModel: PostSetVBTReviewViewModel, onDone: (() -> Void)? = nil) {
        self._viewModel = State(initialValue: viewModel)
        self.onDone = onDone
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if viewModel.recording.tripodMovedWarning {
                        InlineBanner(
                            message: "Tripod movement detected mid-set. Review reps carefully.",
                            systemImage: "exclamationmark.triangle.fill",
                            tone: .warning
                        )
                    }

                    mediaOrBarPathCanvas
                    summaryGrid
                    recalibrationRow
                    repsSection
                }
                .padding()
            }
            .navigationTitle("Set Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await viewModel.toggleKeepVideoForever() }
                    } label: {
                        Label(
                            viewModel.recording.keepVideoForever ? "Kept Forever" : "Keep Forever",
                            systemImage: viewModel.recording.keepVideoForever ? "star.fill" : "star"
                        )
                    }
                    .tint(viewModel.recording.keepVideoForever ? .yellow : .secondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        onDone?()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                if let url = viewModel.videoURL {
                    player = AVPlayer(url: url)
                }
            }
            .onDisappear {
                player?.pause()
                player = nil
            }
        }
    }

    @ViewBuilder
    private var mediaOrBarPathCanvas: some View {
        ZStack(alignment: .topTrailing) {
            if let player {
                VideoPlayer(player: player)
                    .frame(height: 360)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay {
                        BarPathCanvas(reps: viewModel.reps)
                            .allowsHitTesting(false)
                    }
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.secondarySystemBackground))
                    BarPathCanvas(reps: viewModel.reps)
                        .padding(16)
                }
                .frame(height: 280)
                .overlay(alignment: .bottomLeading) {
                    Label("Video pruned — trajectory preserved", systemImage: "waveform.path")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(12)
                }
            }
        }
    }

    private var summaryGrid: some View {
        HStack(spacing: 8) {
            MetricCard(
                title: "Mean Vel",
                value: viewModel.recording.meanVelocityMps.map { String(format: "%.2f m/s", $0) } ?? "—",
                alignment: .center,
                prominent: false
            )
            MetricCard(
                title: "Peak Vel",
                value: viewModel.recording.peakVelocityMps.map { String(format: "%.2f m/s", $0) } ?? "—",
                alignment: .center,
                prominent: false
            )
            MetricCard(
                title: "Vel Loss",
                value: viewModel.recording.velocityLossPct.map { String(format: "%.1f%%", $0) } ?? "—",
                alignment: .center,
                prominent: false
            )
            MetricCard(
                title: "Mean ROM",
                value: viewModel.recording.meanRomCm.map { String(format: "%.0f cm", $0) } ?? "—",
                alignment: .center,
                prominent: false
            )
        }
    }

    private var recalibrationRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Scale Calibration")
                    .font(.subheadline.weight(.medium))
                if let mm = viewModel.recording.calibrationValueMm {
                    Text("\(Int(mm.rounded())) mm (\(viewModel.recording.calibrationMethod.rawValue))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if viewModel.recording.rawTrajectoryPath != nil {
                Menu {
                    Button("450 mm (Olympic Plate)") {
                        Task { await viewModel.recalibratePlateDiameter(newDiameterMm: 450) }
                    }
                    Button("350 mm (Small Bumper)") {
                        Task { await viewModel.recalibratePlateDiameter(newDiameterMm: 350) }
                    }
                    Button("250 mm (Change Plate)") {
                        Task { await viewModel.recalibratePlateDiameter(newDiameterMm: 250) }
                    }
                } label: {
                    Label("Recalibrate Plate", systemImage: "ruler")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.isRecalibrating)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private var repsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Repetitions (\(viewModel.reps.filter { !$0.isExcluded }.count) included)")
                .font(.headline)

            ForEach(viewModel.reps) { rep in
                HStack {
                    Button {
                        Task { await viewModel.toggleRepExcluded(repId: rep.id) }
                    } label: {
                        Image(systemName: rep.isExcluded ? "circle" : "checkmark.circle.fill")
                            .foregroundStyle(rep.isExcluded ? Color.secondary : Color.accentColor)
                            .font(.title3)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(rep.isExcluded ? "Include Rep \(rep.repNumber)" : "Exclude Rep \(rep.repNumber)")

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rep \(rep.repNumber)")
                            .font(.subheadline.weight(.semibold))
                            .strikethrough(rep.isExcluded)
                        Text(String(format: "ROM %.0f cm · Conc %d ms", rep.romCm, rep.concentricDurationMs))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(format: "%.2f m/s", rep.meanVelocityMps))
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle(rep.isExcluded ? .secondary : .primary)
                        Text(String(format: "Peak %.2f", rep.peakVelocityMps))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}
