import AVFoundation
import AVKit
import SwiftUI
import TrainingCore
import VBTMath

public struct PostSetVBTReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var viewModel: PostSetVBTReviewViewModel
    @State private var player: AVPlayer?
    @State private var videoAspectSize: CGSize = CGSize(width: 9, height: 16)
    @State private var isLoadingVideo: Bool = false
    @State private var isPlaying: Bool = false
    @State private var isScrubbing: Bool = false
    @State private var currentTimeSec: Double = 0
    @State private var durationSec: Double = 0
    @State private var timeObserverToken: Any?
    @State private var endObserverToken: NSObjectProtocol?
    @State private var isSeekInFlight: Bool = false
    @State private var pendingSeekSeconds: Double?
    @State private var isFullScreenReview: Bool = false

    private let onDone: (() -> Void)?

    public init(viewModel: PostSetVBTReviewViewModel, onDone: (() -> Void)? = nil) {
        self._viewModel = State(initialValue: viewModel)
        self.onDone = onDone
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if viewModel.recording.tripodMovedWarning {
                        InlineBanner(
                            message: "Tripod movement detected mid-set. Review reps carefully.",
                            systemImage: "exclamationmark.triangle.fill",
                            tone: .warning
                        )
                    }

                    mediaOrBarPathCanvas

                    if player != nil && durationSec > 0 {
                        playbackControlsCard
                    }

                    Picker("Analysis Mode", selection: $viewModel.trackingMode) {
                        Text("Velocity").tag(JumpTrackingMode.velocity)
                        Text("Jump Height").tag(JumpTrackingMode.jumpHeight)
                    }
                    .pickerStyle(.segmented)

                    if viewModel.trackingMode == .jumpHeight {
                        jumpSummaryGrid
                        jumpTimestampCard
                    } else {
                        summaryGrid
                        recalibrationRow
                    }

                    repsSection
                }
                .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal)
                .padding(.vertical, 12)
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
            .task {
                if let url = viewModel.videoURL, player == nil {
                    await preparePlayer(url: url)
                }
            }
            .onDisappear {
                guard !isFullScreenReview else { return }
                tearDownPlayer()
            }
            .fullScreenCover(isPresented: $isFullScreenReview) {
                fullScreenReviewView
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
                        GeometryReader { geo in
                            let videoRect = AVMakeRect(
                                aspectRatio: videoAspectSize,
                                insideRect: CGRect(origin: .zero, size: geo.size)
                            )
                            BarPathCanvas(reps: viewModel.reps)
                                .frame(width: videoRect.width, height: videoRect.height)
                                .clipped()
                                .position(x: videoRect.midX, y: videoRect.midY)
                        }
                        .allowsHitTesting(false)
                    }

                if horizontalSizeClass == .regular {
                    Button {
                        isFullScreenReview = true
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(10)
                    .accessibilityLabel("Expand full-screen review")
                }
            } else if isLoadingVideo {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.secondarySystemBackground))
                    ProgressView("Preparing video…")
                }
                .frame(height: 360)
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

    private var playbackControlsCard: some View {
        let frameStep = 1.0 / Double(max(30, viewModel.recording.fps))

        return VStack(spacing: 10) {
            Slider(
                value: Binding(
                    get: { min(currentTimeSec, max(0.01, durationSec)) },
                    set: { newVal in
                        currentTimeSec = newVal
                        seekExact(to: newVal)
                    }
                ),
                in: 0...max(0.01, durationSec)
            ) { editing in
                isScrubbing = editing
                if editing {
                    pausePlayback()
                }
            }
            .tint(Theme.Colors.accent)

            HStack(spacing: 10) {
                Button {
                    togglePlayback()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.body.weight(.semibold))
                        .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                        .background(Color(.tertiarySystemFill), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPlaying ? "Pause video" : "Play video")

                Button {
                    pausePlayback()
                    seekExact(to: max(0, currentTimeSec - frameStep))
                } label: {
                    Image(systemName: "backward.frame.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                        .background(Color(.tertiarySystemFill), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Step back 1 frame")

                Button {
                    pausePlayback()
                    seekExact(to: min(durationSec, currentTimeSec + frameStep))
                } label: {
                    Image(systemName: "forward.frame.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                        .background(Color(.tertiarySystemFill), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Step forward 1 frame")

                Spacer()

                Text("\(formatPlaybackTime(currentTimeSec)) / \(formatPlaybackTime(durationSec))")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func formatPlaybackTime(_ seconds: Double) -> String {
        let clamped = max(0, seconds)
        let mins = Int(clamped) / 60
        let secs = clamped.truncatingRemainder(dividingBy: 60)
        return String(format: "%d:%05.2f", mins, secs)
    }

    private func preparePlayer(url: URL) async {
        isLoadingVideo = true
        defer { isLoadingVideo = false }

        let asset = AVURLAsset(url: url)
        let tracks = try? await asset.loadTracks(withMediaType: .video)
        if let track = tracks?.first,
           let naturalSize = try? await track.load(.naturalSize),
           let transform = try? await track.load(.preferredTransform) {
            let transformed = naturalSize.applying(transform)
            let w = abs(transformed.width)
            let h = abs(transformed.height)
            if w > 0, h > 0 {
                videoAspectSize = CGSize(width: w, height: h)
            }
        }

        let loadedDuration = try? await asset.load(.duration)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 1.0

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.actionAtItemEnd = .pause

        // Wait briefly for item readiness so t = 0 renders cleanly before displaying controls.
        for _ in 0..<40 {
            if Task.isCancelled { return }
            if item.status != .unknown { break }
            try? await Task.sleep(for: .milliseconds(30))
        }

        await avPlayer.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)

        let rawDuration = CMTimeGetSeconds(loadedDuration ?? item.duration)
        durationSec = (rawDuration.isFinite && rawDuration > 0) ? rawDuration : 0
        currentTimeSec = 0
        isPlaying = false

        let interval = CMTime(value: 1, timescale: 30)
        timeObserverToken = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            let sec = CMTimeGetSeconds(time)
            Task { @MainActor in
                guard !isScrubbing, sec.isFinite else { return }
                currentTimeSec = max(0, sec)
            }
        }

        endObserverToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { _ in
            Task { @MainActor in
                isPlaying = false
            }
        }

        player = avPlayer
    }

    private func tearDownPlayer() {
        player?.pause()
        player?.currentItem?.cancelPendingSeeks()
        pendingSeekSeconds = nil
        isSeekInFlight = false
        isPlaying = false
        if let token = timeObserverToken {
            player?.removeTimeObserver(token)
            timeObserverToken = nil
        }
        if let endToken = endObserverToken {
            NotificationCenter.default.removeObserver(endToken)
            endObserverToken = nil
        }
        player = nil
    }

    private func togglePlayback() {
        guard let player else { return }
        if isPlaying {
            pausePlayback()
        } else {
            if durationSec > 0, currentTimeSec >= safeMaxSeekSeconds - 0.02 {
                currentTimeSec = 0
                player.currentItem?.cancelPendingSeeks()
                pendingSeekSeconds = nil
                isSeekInFlight = false
                player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                    Task { @MainActor in
                        player.play()
                        isPlaying = true
                    }
                }
            } else {
                player.play()
                isPlaying = true
            }
        }
    }

    private func pausePlayback() {
        player?.pause()
        isPlaying = false
    }

    private var safeMaxSeekSeconds: Double {
        guard durationSec > 0 else { return 0 }
        return max(0, durationSec - min(0.02, durationSec * 0.01))
    }

    private func seekExact(to seconds: Double) {
        let clamped = max(0, min(seconds, safeMaxSeekSeconds))
        pendingSeekSeconds = clamped
        if !isSeekInFlight {
            drainPendingSeek()
        }
    }

    private func drainPendingSeek() {
        guard let player, let targetSeconds = pendingSeekSeconds else {
            isSeekInFlight = false
            return
        }
        pendingSeekSeconds = nil
        isSeekInFlight = true
        player.currentItem?.cancelPendingSeeks()
        let target = CMTime(seconds: targetSeconds, preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
            Task { @MainActor in
                isSeekInFlight = false
                if pendingSeekSeconds != nil {
                    drainPendingSeek()
                }
            }
        }
    }

    private func resolveVideoAspectSize(url: URL) async -> CGSize? {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let naturalSize = try? await track.load(.naturalSize),
              let transform = try? await track.load(.preferredTransform) else {
            return nil
        }
        let transformed = naturalSize.applying(transform)
        let width = abs(transformed.width)
        let height = abs(transformed.height)
        guard width > 0, height > 0 else { return nil }
        return CGSize(width: width, height: height)
    }

    private var jumpSummaryGrid: some View {
        let best = viewModel.bestJumpRep
        let bestMetrics = best.flatMap { viewModel.jumpMetrics(for: $0) }
        let activeMetrics = viewModel.draftJumpMetrics ?? bestMetrics
        let activeFlightMs = viewModel.draftJumpMetrics.map { $0.flightTimeSeconds * 1000.0 } ?? best?.flightTimeMs

        let heightText = activeMetrics.map { String(format: "%.1f cm", $0.jumpHeightCm) } ?? "—"
        let flightText = activeFlightMs.map { String(format: "%.0f ms", $0) } ?? "—"
        let takeoffText = activeMetrics.map { String(format: "%.2f m/s", $0.takeoffVelocityMps) } ?? "—"
        let fourthTitle: String
        let fourthValue: String
        if let rsi = activeMetrics?.reactiveStrengthIndex {
            fourthTitle = "RSI"
            fourthValue = String(format: "%.2f", rsi)
        } else if viewModel.draftJumpMetrics != nil {
            fourthTitle = "Draft"
            fourthValue = "Ready"
        } else {
            fourthTitle = "Best Rep"
            fourthValue = best.map { "#\($0.repNumber)" } ?? "—"
        }

        return HStack(spacing: 8) {
            MetricCard(title: "Jump Height", value: heightText, alignment: .center, prominent: false)
            MetricCard(title: "Flight Time", value: flightText, alignment: .center, prominent: false)
            MetricCard(title: "Takeoff Vel", value: takeoffText, alignment: .center, prominent: false)
            MetricCard(title: fourthTitle, value: fourthValue, alignment: .center, prominent: false)
        }
    }

    private var jumpTimestampCard: some View {
        let canSave = viewModel.canSaveDraftJump
        let previewMetrics = viewModel.draftJumpMetrics

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Jump Timestamps", systemImage: "figure.jumprope")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if viewModel.hasJumpTimestamps {
                    Button("Clear") {
                        viewModel.clearJumpTimestamps()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                timestampCaptureButton(title: "Set Touchdown", timestamp: viewModel.touchdownSec) {
                    viewModel.touchdownSec = currentPlayerTimestamp()
                }
                timestampCaptureButton(title: "Set Takeoff", timestamp: viewModel.takeoffSec) {
                    viewModel.takeoffSec = currentPlayerTimestamp()
                }
                timestampCaptureButton(title: "Set Landing", timestamp: viewModel.landingSec) {
                    viewModel.landingSec = currentPlayerTimestamp()
                }
            }

            if let previewMetrics {
                HStack(spacing: 12) {
                    Text(String(format: "%.1f cm", previewMetrics.jumpHeightCm))
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(Theme.Colors.optimal)
                    Text(String(format: "%.0f ms", previewMetrics.flightTimeSeconds * 1000.0))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text(String(format: "%.2f m/s", previewMetrics.takeoffVelocityMps))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if let rsi = previewMetrics.reactiveStrengthIndex {
                        Text(String(format: "RSI %.2f", rsi))
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Theme.Colors.accent)
                    }
                    Spacer()
                }
            }

            Button {
                Task {
                    await viewModel.saveDraftJump()
                }
            } label: {
                Label("Save Jump", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canSave)
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var fullScreenReviewView: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Picker("Analysis Mode", selection: $viewModel.trackingMode) {
                    Text("Velocity").tag(JumpTrackingMode.velocity)
                    Text("Jump Height").tag(JumpTrackingMode.jumpHeight)
                }
                .pickerStyle(.segmented)

                Button {
                    isFullScreenReview = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                        .background(Theme.Colors.surfaceElevated, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Exit full-screen review")
            }

            if let player {
                VideoPlayer(player: player)
                    .aspectRatio(videoAspectSize, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay {
                        GeometryReader { geo in
                            let videoRect = AVMakeRect(
                                aspectRatio: videoAspectSize,
                                insideRect: CGRect(origin: .zero, size: geo.size)
                            )
                            BarPathCanvas(reps: viewModel.reps)
                                .frame(width: videoRect.width, height: videoRect.height)
                                .clipped()
                                .position(x: videoRect.midX, y: videoRect.midY)
                        }
                        .allowsHitTesting(false)
                    }
            }

            if viewModel.trackingMode == .jumpHeight {
                jumpSummaryGrid
                jumpTimestampCard
            } else {
                summaryGrid
            }

            if player != nil && durationSec > 0 {
                playbackControlsCard
            }
        }
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
        .background(Theme.Colors.surfaceBase.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func timestampCaptureButton(title: String, timestamp: Double?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(timestamp.map { String(format: "%.3fs", $0) } ?? "—")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(timestamp == nil ? .secondary : .primary)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
            .padding(.horizontal, 6)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func currentPlayerTimestamp() -> Double? {
        if player != nil {
            return max(0, currentTimeSec)
        }
        return nil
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
                .padding(.top, Theme.Spacing.sm)
                .fixedSize(horizontal: false, vertical: true)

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

                    if let jumpMetrics = viewModel.jumpMetrics(for: rep), let flightMs = rep.flightTimeMs {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Rep \(rep.repNumber)")
                                .font(.subheadline.weight(.semibold))
                                .strikethrough(rep.isExcluded)
                            Text(String(format: "Flight %.0f ms · Takeoff %.2f m/s", flightMs, jumpMetrics.takeoffVelocityMps))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(String(format: "%.1f cm", jumpMetrics.jumpHeightCm))
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(rep.isExcluded ? .secondary : .primary)
                            if let rsi = jumpMetrics.reactiveStrengthIndex {
                                Text(String(format: "RSI %.2f", rsi))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else if isLoadingVideo {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.secondarySystemBackground))
                    ProgressView("Preparing video…")
                }
                .frame(height: 360)
            } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Rep \(rep.repNumber)")
                                .font(.subheadline.weight(.semibold))
                                .strikethrough(rep.isExcluded)
                            Text(String(format: "ROM %.0f cm · Conc %d ms", rep.romCm, rep.concentricDurationMs))
                                .font(.caption.monospacedDigit())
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
                }
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}

#Preview("iPad Pro Portrait Video — Dark Mode") {
    let recordingId = UUID()
    let rep1Path = (0...10).map { i in
        BarPathPoint(xMeters: 0.45 + 0.03 * sin(Double(i) * 0.35), yMeters: 0.65 + 0.07 * Double(i))
    }
    let rep2Path = (0...10).map { i in
        BarPathPoint(xMeters: 0.48 + 0.04 * sin(Double(i) * 0.35), yMeters: 0.65 + 0.068 * Double(i))
    }
    let sampleReps = [
        VBTRep(
            vbtSetRecordingId: recordingId,
            repNumber: 1,
            startTimestampSec: 0,
            peakTimestampSec: 0.3,
            endTimestampSec: 0.65,
            meanVelocityMps: 1.03,
            peakVelocityMps: 1.45,
            romCm: 65,
            concentricDurationMs: 650,
            eccentricDurationMs: 1100,
            barPath: rep1Path
        ),
        VBTRep(
            vbtSetRecordingId: recordingId,
            repNumber: 2,
            startTimestampSec: 2.0,
            peakTimestampSec: 2.25,
            endTimestampSec: 2.55,
            meanVelocityMps: 1.65,
            peakVelocityMps: 2.05,
            romCm: 68,
            concentricDurationMs: 550,
            eccentricDurationMs: 950,
            barPath: rep2Path
        )
    ]

    ZStack {
        Color.black
        GeometryReader { geo in
            let videoRect = AVMakeRect(
                aspectRatio: CGSize(width: 9, height: 16),
                insideRect: CGRect(origin: .zero, size: geo.size)
            )
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.white.opacity(0.08))
                .frame(width: videoRect.width, height: videoRect.height)
                .position(x: videoRect.midX, y: videoRect.midY)

            BarPathCanvas(reps: sampleReps)
                .frame(width: videoRect.width, height: videoRect.height)
                .clipped()
                .position(x: videoRect.midX, y: videoRect.midY)
        }
    }
    .frame(width: 760, height: 360)
    .clipShape(RoundedRectangle(cornerRadius: 16))
    .padding()
    .preferredColorScheme(.dark)
}
