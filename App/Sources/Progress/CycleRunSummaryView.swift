import Persistence
import SwiftUI
import TrainingCore

private struct RunBlockGroup: Identifiable {
    let id: String
    let label: String
    let exerciseGroups: [RunExerciseGroup]
    let completedSets: Int
    let totalSets: Int
    let volumeDisplay: Double
    let avgRpe: Double?
    let avgVelocityMps: Double?
    let bestHoldSeconds: Int?
    let deltaVolumeDisplay: Double?
    let topSetSummary: String?
}

private struct RunExerciseGroup: Identifiable {
    let id: String
    let exerciseName: String
    let sets: [LoggedSet]
}

public struct CycleRunSummaryView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let summary: CycleSummaryDTO
    private let usesPreviewData: Bool

    @State private var sessions: [WorkoutSessionDetail] = []
    @State private var exercisesById: [UUID: Exercise] = [:]
    @State private var velocityBySetId: [UUID: Double] = [:]
    @State private var recordingsBySetId: [UUID: (recording: VBTSetRecording, reps: [VBTRep])] = [:]
    @State private var replayReviewTarget: PostSetVBTReviewViewModel?
    @State private var priorBlockVolumeKgByLabel: [String: Double] = [:]
    @State private var selectedSessionId: UUID?
    @State private var expandedBlocks: Set<String> = []
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?

    public init(summary: CycleSummaryDTO) {
        self.summary = summary
        self.usesPreviewData = false
    }

    internal init(
        summary: CycleSummaryDTO,
        previewSessions: [WorkoutSessionDetail],
        previewExercises: [Exercise],
        previewVelocityBySetId: [UUID: Double] = [:]
    ) {
        self.summary = summary
        self.usesPreviewData = true
        self._sessions = State(initialValue: previewSessions)
        self._exercisesById = State(initialValue: Dictionary(uniqueKeysWithValues: previewExercises.map { ($0.id, $0) }))
        self._velocityBySetId = State(initialValue: previewVelocityBySetId)
        let firstBlock = previewSessions.flatMap(\.loggedSets).map(\.blockLabel).sorted().first
        if let firstBlock {
            self._expandedBlocks = State(initialValue: [firstBlock])
        }
    }

    private var displayUnit: WeightUnit {
        container.currentUser?.preferredWeightUnit ?? .lb
    }

    private var scopedSets: [LoggedSet] {
        if let selectedSessionId,
           let match = sessions.first(where: { $0.session.id == selectedSessionId }) {
            return match.loggedSets
        }
        return sessions.flatMap(\.loggedSets)
    }

    private var scopedVolumeDisplay: Double {
        let kg = RunComparisonEngine.sessionVolumeKg(sets: scopedSets)
        return WeightMath.fromKilograms(kg, to: displayUnit)
    }

    private var blockGroups: [RunBlockGroup] {
        let unit = displayUnit
        let groupedByBlock = Dictionary(grouping: scopedSets, by: \.blockLabel)
        return groupedByBlock.keys.sorted().map { label in
            let setsInBlock = (groupedByBlock[label] ?? []).sorted {
                if $0.exerciseOrder != $1.exerciseOrder {
                    return $0.exerciseOrder < $1.exerciseOrder
                }
                return $0.setNumber < $1.setNumber
            }

            var orderedExerciseIds: [UUID] = []
            for s in setsInBlock where !orderedExerciseIds.contains(s.exerciseId) {
                orderedExerciseIds.append(s.exerciseId)
            }

            let exGroups: [RunExerciseGroup] = orderedExerciseIds.map { exId in
                let exSets = setsInBlock.filter { $0.exerciseId == exId }
                let name = exercisesById[exId]?.name ?? "Exercise"
                return RunExerciseGroup(id: "\(label)-\(exId.uuidString)", exerciseName: name, sets: exSets)
            }

            let completed = setsInBlock.filter(\.isCompleted)
            let volumeKg = RunComparisonEngine.sessionVolumeKg(sets: completed)
            let volumeDisplay = WeightMath.fromKilograms(volumeKg, to: unit)
            let rpes = completed.compactMap(\.rpeActual)
            let avgRpe = rpes.isEmpty ? nil : (rpes.reduce(0, +) / Double(rpes.count))
            let velocities = completed.compactMap { velocityBySetId[$0.id] }
            let avgVel = velocities.isEmpty ? nil : (velocities.reduce(0, +) / Double(velocities.count))
            let bestHold = completed.compactMap(\.durationSeconds).filter { $0 > 0 }.max()
            let deltaDisplay: Double? = {
                guard selectedSessionId == nil,
                      let priorKg = priorBlockVolumeKgByLabel[label],
                      volumeKg > 0 || priorKg > 0 else { return nil }
                return WeightMath.fromKilograms(volumeKg - priorKg, to: unit)
            }()

            let topSummary = computeTopSetSummary(sets: completed, unit: unit, bestHoldSeconds: bestHold)
            let filterScopeKey = selectedSessionId?.uuidString ?? "all"

            return RunBlockGroup(
                id: "\(filterScopeKey)-\(label)",
                label: label,
                exerciseGroups: exGroups,
                completedSets: completed.count,
                totalSets: setsInBlock.count,
                volumeDisplay: volumeDisplay,
                avgRpe: avgRpe,
                avgVelocityMps: avgVel,
                bestHoldSeconds: bestHold,
                deltaVolumeDisplay: deltaDisplay,
                topSetSummary: topSummary
            )
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                if let errorMessage {
                    InlineBanner(
                        message: errorMessage,
                        systemImage: "exclamationmark.triangle.fill",
                        tone: .error,
                        retryTitle: "Retry"
                    ) {
                        Task { await load() }
                    }
                }

                heroCard

                if sessions.count > 1 {
                    sessionFilterStrip
                }

                if isLoading && sessions.isEmpty {
                    ProgressView("Loading run breakdown…")
                        .frame(maxWidth: .infinity, minHeight: 160)
                        .glassCard()
                } else if blockGroups.isEmpty {
                    ContentUnavailableView(
                        "No Sessions Logged Yet",
                        systemImage: "figure.strengthtraining.traditional",
                        description: Text("Complete a workout in this cycle run to inspect block volume, sets, and performance metrics.")
                    )
                    .padding(.vertical, Theme.Spacing.xl)
                    .frame(maxWidth: .infinity)
                    .glassCard()
                } else {
                    blockBreakdownSection
                }
            }
            .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)
            .padding(.bottom, Theme.Spacing.xxl)
        }
        .editorialAmbientBackground(accent: Theme.TabAccent.history)
        .navigationTitle("\(summary.cycleName) · Run #\(summary.runNumber)")
        .navigationBarTitleDisplayMode(.inline)
        .hidesFloatingTabBar()
        .onChange(of: selectedSessionId) { _, _ in
            let validLabels = Set(blockGroups.map(\.label))
            if expandedBlocks.intersection(validLabels).isEmpty, let first = blockGroups.first?.label {
                expandedBlocks.insert(first)
            }
        }
        .task {
            guard !usesPreviewData else { return }
            await load()
        }
        .refreshable {
            guard !usesPreviewData else { return }
            await load()
        }
        .sheet(item: $replayReviewTarget) { reviewVM in
            PostSetVBTReviewView(viewModel: reviewVM)
        }
    }

    // MARK: - 1. Hero Card

    private var heroCard: some View {
        let planned = max(1, summary.plannedSessions)
        let scheduledDone = min(summary.completedSessions, summary.plannedSessions)
        let extraCount = max(0, summary.completedSessions - summary.plannedSessions)
        let fraction = min(1.0, Double(scheduledDone) / Double(planned))
        let completedSetCount = scopedSets.filter(\.isCompleted).count
        let totalVolumeDisplay = WeightMath.fromKilograms(summary.totalVolumeKg, to: displayUnit)

        return VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            HStack(alignment: .top, spacing: Theme.Spacing.md) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text("CYCLE RUN SUMMARY")
                        .font(.caption.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.TabAccent.history.primary)

                    Text(summary.cycleName)
                        .font(.title2.bold())
                        .tracking(-0.3)
                        .foregroundStyle(.primary)
                }

                Spacer()

                HStack(spacing: Theme.Spacing.xs) {
                    Text("Run #\(summary.runNumber)")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(Theme.TabAccent.history.primary)
                        .padding(.horizontal, Theme.Spacing.md)
                        .padding(.vertical, 5)
                        .background(Theme.TabAccent.history.tint, in: Capsule())

                    if extraCount > 0 {
                        Text("+\(extraCount) extra")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(Theme.Colors.violet)
                            .padding(.horizontal, Theme.Spacing.sm + 2)
                            .padding(.vertical, 5)
                            .background(Theme.Colors.violetTint, in: Capsule())
                    }
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.Colors.surfaceElevated)
                    Capsule()
                        .fill(Theme.TabAccent.history.gradient)
                        .frame(width: max(8, proxy.size.width * fraction))
                }
            }
            .frame(height: 6)

            HStack(spacing: Theme.Spacing.md) {
                heroMetricPill(
                    title: "Scheduled",
                    value: "\(scheduledDone)/\(summary.plannedSessions)",
                    tint: Theme.TabAccent.history.primary
                )

                heroMetricPill(
                    title: selectedSessionId == nil ? "Run Volume" : "Session Volume",
                    value: "\(formattedCompactNumber(selectedSessionId == nil ? totalVolumeDisplay : scopedVolumeDisplay)) \(displayUnit.rawValue)",
                    tint: Theme.Colors.optimal
                )

                heroMetricPill(
                    title: "Logged Sets",
                    value: "\(completedSetCount)",
                    tint: Theme.Colors.violet
                )
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    private func heroMetricPill(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.bold))
                .fontDesign(.rounded)
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.md)
        .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
    }

    // MARK: - 2. Session Filter Strip

    private var sessionFilterStrip: some View {
        let titleCounts = Dictionary(grouping: sessions, by: { $0.session.titleSnapshot }).mapValues(\.count)
        let sortedSessions = sessions.sorted(by: { $0.session.performedAt > $1.session.performedAt })

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Spacing.sm) {
                sessionFilterChip(id: nil, title: "All Sessions")
                ForEach(sortedSessions, id: \.session.id) { detail in
                    let hasDuplicateTitle = (titleCounts[detail.session.titleSnapshot] ?? 0) > 1
                    let chipTitle = hasDuplicateTitle
                        ? "\(detail.session.titleSnapshot) · \(detail.session.performedAt.formatted(.dateTime.day().month(.abbreviated)))"
                        : detail.session.titleSnapshot
                    sessionFilterChip(
                        id: detail.session.id,
                        title: chipTitle
                    )
                }
            }
        }
    }

    private func sessionFilterChip(id: UUID?, title: String) -> some View {
        let isSelected = selectedSessionId == id
        return Button {
            if reduceMotion {
                selectedSessionId = id
            } else {
                withAnimation(.snappy(duration: 0.25)) {
                    selectedSessionId = id
                }
            }
        } label: {
            Text(title)
                .font(.caption.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Theme.TabAccent.history.onPrimary : .secondary)
                .lineLimit(1)
                .padding(.horizontal, Theme.Spacing.md)
                .frame(minHeight: 36)
                .background(
                    isSelected ? AnyShapeStyle(Theme.TabAccent.history.gradient) : AnyShapeStyle(Theme.Colors.surfaceElevated),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 3. Collapsible Block Breakdown & Analysis

    private var blockBreakdownSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text("BLOCK & EXERCISE BREAKDOWN")
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.xs)

            ForEach(blockGroups) { block in
                blockDisclosureCard(block)
            }
        }
    }

    private func blockDisclosureCard(_ block: RunBlockGroup) -> some View {
        let isExpanded = expandedBlocks.contains(block.label)

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Button {
                if reduceMotion {
                    toggleBlock(block.label)
                } else {
                    withAnimation(.snappy(duration: 0.25)) {
                        toggleBlock(block.label)
                    }
                }
            } label: {
                HStack(spacing: Theme.Spacing.md) {
                    Text(block.label)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .fontDesign(.rounded)
                        .foregroundStyle(Theme.TabAccent.history.primary)
                        .frame(width: 32, height: 32)
                        .background(Theme.TabAccent.history.tint, in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Block \(block.label)")
                            .font(.headline)
                            .foregroundStyle(.primary)

                        HStack(spacing: Theme.Spacing.xs + 2) {
                            Text("\(block.completedSets)/\(block.totalSets) sets")
                            if block.volumeDisplay > 0 {
                                Text("·")
                                Text("\(formattedCompactNumber(block.volumeDisplay)) \(displayUnit.rawValue)")
                            }
                            if let avgRpe = block.avgRpe {
                                Text("·")
                                Text("RPE \(avgRpe.formatted(.number.precision(.fractionLength(0...1))))")
                            }
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
                .frame(minHeight: Theme.Layout.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    ForEach(block.exerciseGroups) { exGroup in
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs + 2) {
                            Text(exGroup.exerciseName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)

                            VStack(spacing: 0) {
                                ForEach(Array(exGroup.sets.enumerated()), id: \.element.id) { idx, set in
                                    setSummaryRow(set)

                                    if idx < exGroup.sets.count - 1 {
                                        Rectangle()
                                            .fill(Theme.Colors.hairline)
                                            .frame(height: 0.5)
                                    }
                                }
                            }
                            .padding(.horizontal, Theme.Spacing.md)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        }
                    }

                    // Deterministic Per-Block Analysis Callout
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs + 2) {
                        Label("BLOCK \(block.label) ANALYSIS", systemImage: "chart.bar.xaxis")
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.TabAccent.history.primary)

                        HStack(spacing: Theme.Spacing.md) {
                            analysisStat("Completed", value: "\(block.completedSets)/\(block.totalSets) sets")

                            if block.volumeDisplay > 0 {
                                analysisStat("Volume", value: "\(formattedCompactNumber(block.volumeDisplay)) \(displayUnit.rawValue)")
                            } else if let hold = block.bestHoldSeconds {
                                analysisStat("Best Hold", value: String(format: "%d:%02d", hold / 60, hold % 60))
                            }

                            if let avgVel = block.avgVelocityMps {
                                analysisStat("Mean Speed", value: String(format: "%.2f m/s", avgVel))
                            } else if let delta = block.deltaVolumeDisplay {
                                let sign = delta >= 0 ? "+" : "-"
                                let mag = formattedCompactNumber(abs(delta))
                                analysisStat("vs. Prior Run", value: "\(sign)\(mag) \(displayUnit.rawValue)")
                            } else if let avgRpe = block.avgRpe {
                                analysisStat("Avg RPE", value: avgRpe.formatted(.number.precision(.fractionLength(0...1))))
                            }
                        }

                        if let topSetSummary = block.topSetSummary {
                            Text(topSetSummary)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(Theme.Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.TabAccent.history.tint.opacity(0.65), in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    private func setSummaryRow(_ set: LoggedSet) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            Text("Set \(set.setNumber)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .leading)

            Text(formattedSetPerformance(set))
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .fontDesign(.rounded)
                .foregroundStyle(set.isCompleted ? .primary : .secondary)

            Spacer()

            if let rpe = set.rpeActual {
                Text("RPE \(rpe.formatted(.number.precision(.fractionLength(0...1))))")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundStyle(.secondary)
            }

            if let vel = velocityBySetId[set.id] {
                Text(String(format: "%.2f m/s", vel))
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .foregroundStyle(Theme.Colors.optimal)
            }

            if let saved = recordingsBySetId[set.id],
               saved.recording.videoLocalPath != nil || saved.recording.rawTrajectoryPath != nil {
                Button {
                    replayReviewTarget = PostSetVBTReviewViewModel(
                        recording: saved.recording,
                        reps: saved.reps,
                        vbtRecordingRepository: container.vbtRecordingRepository,
                        clipStorageManager: container.clipStorageManager
                    )
                } label: {
                    Image(systemName: "play.circle.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.Colors.accent)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Replay set \(set.setNumber) recording")
            }

            Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.subheadline)
                .foregroundStyle(set.isCompleted ? AnyShapeStyle(Theme.Colors.optimal) : AnyShapeStyle(.tertiary))
        }
        .padding(.vertical, Theme.Spacing.sm)
    }

    private func analysisStat(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.bold))
                .fontDesign(.rounded)
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Helpers & Loading

    private func toggleBlock(_ label: String) {
        if expandedBlocks.contains(label) {
            expandedBlocks.remove(label)
        } else {
            expandedBlocks.insert(label)
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let loadedSessions = container.workoutRepository.fetchSessions(cycleRunId: summary.cycleRunId)
            async let loadedExercises = container.exerciseRepository.fetchAll(
                search: nil,
                category: nil,
                equipment: nil,
                vbtOnly: false
            )
            let fetchedSessions = try await loadedSessions
            let fetchedExercises = try await loadedExercises

            var velMap: [UUID: Double] = [:]
            var recMap: [UUID: (recording: VBTSetRecording, reps: [VBTRep])] = [:]
            for detail in fetchedSessions {
                for set in detail.loggedSets where set.isCompleted {
                    let recordings = try await container.vbtRecordingRepository.fetchRecordings(for: set.id)
                    if let latest = recordings.last {
                        recMap[set.id] = (latest.recording, latest.reps)
                        if let mean = latest.recording.meanVelocityMps, mean > 0 {
                            velMap[set.id] = mean
                        }
                    }
                }
            }

            var priorMap: [String: Double] = [:]
            if summary.runNumber > 1 {
                let allRuns = try await container.workoutRepository.fetchActiveCycleRuns()
                if let currentRun = allRuns.first(where: { $0.id == summary.cycleRunId }),
                   let priorRun = allRuns.first(where: {
                       $0.cycleTemplateId == currentRun.cycleTemplateId && $0.runNumber == summary.runNumber - 1
                   }) {
                    let priorSessions = try await container.workoutRepository.fetchSessions(cycleRunId: priorRun.id)
                    let priorGrouped = Dictionary(grouping: priorSessions.flatMap(\.loggedSets).filter(\.isCompleted), by: \.blockLabel)
                    for (label, sets) in priorGrouped {
                        priorMap[label] = RunComparisonEngine.sessionVolumeKg(sets: sets)
                    }
                }
            }

            sessions = fetchedSessions
            exercisesById = Dictionary(uniqueKeysWithValues: fetchedExercises.map { ($0.id, $0) })
            velocityBySetId = velMap
            recordingsBySetId = recMap
            priorBlockVolumeKgByLabel = priorMap
            if expandedBlocks.isEmpty, let first = fetchedSessions.flatMap(\.loggedSets).map(\.blockLabel).sorted().first {
                expandedBlocks.insert(first)
            }
            errorMessage = nil
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }

    private func formattedSetPerformance(_ set: LoggedSet) -> String {
        var parts: [String] = []
        if let h = set.heightValue, let hu = set.heightUnit {
            parts.append("\(h.formatted(.number.precision(.fractionLength(0...1)))) \(hu.rawValue)")
        }
        if let w = set.weightValue, w > 0 {
            let kg = WeightMath.toKilograms(w, unit: set.weightUnit)
            let converted = WeightMath.fromKilograms(kg, to: displayUnit)
            let suffix = set.isPerHand ? "/hand" : ""
            parts.append("\(converted.formatted(.number.precision(.fractionLength(0...1)))) \(displayUnit.rawValue)\(suffix)")
        }
        if let reps = set.repsCompleted {
            let scope = set.repsScope == .each ? " each" : ""
            parts.append("× \(reps)\(scope)")
        } else if let secs = set.durationSeconds {
            let mins = secs / 60
            let rem = secs % 60
            parts.append(String(format: "%d:%02d", mins, rem))
        }
        return parts.isEmpty ? "—" : parts.joined(separator: " ")
    }

    private func computeTopSetSummary(sets: [LoggedSet], unit: WeightUnit, bestHoldSeconds: Int?) -> String? {
        var bestWeightKg = 0.0
        var bestReps: Int?
        var bestE1RMKg = 0.0

        for set in sets {
            guard let raw = set.weightValue, raw > 0 else { continue }
            let kg = WeightMath.toKilograms(raw, unit: set.weightUnit)
            if kg > bestWeightKg {
                bestWeightKg = kg
                bestReps = set.repsCompleted
            }
            if let reps = set.repsCompleted, reps > 0 {
                bestE1RMKg = max(bestE1RMKg, WeightMath.estimated1RM(weightKg: kg, reps: reps))
            }
        }

        if bestWeightKg > 0 {
            let topDisplay = WeightMath.fromKilograms(bestWeightKg, to: unit).formatted(.number.precision(.fractionLength(0...1)))
            let e1rmDisplay = WeightMath.fromKilograms(bestE1RMKg, to: unit).formatted(.number.precision(.fractionLength(0...1)))
            if let bestReps {
                return "Top set: \(topDisplay) \(unit.rawValue) × \(bestReps) · Est. 1RM \(e1rmDisplay) \(unit.rawValue)"
            }
            return "Top load: \(topDisplay) \(unit.rawValue)"
        }

        if let bestHoldSeconds, bestHoldSeconds > 0 {
            return String(format: "Best hold: %d:%02d", bestHoldSeconds / 60, bestHoldSeconds % 60)
        }
        return nil
    }

    private func formattedCompactNumber(_ value: Double) -> String {
        if value >= 10_000 {
            return String(format: "%.1fk", value / 1_000.0)
        }
        return value.formatted(.number.precision(.fractionLength(0)))
    }
}

// MARK: - Previews

@MainActor
private enum CycleRunPreviewFactory {
    static func populated() -> (AppContainer, CycleSummaryDTO, [WorkoutSessionDetail], [Exercise], [UUID: Double]) {
        let container = try! AppContainer.makeInMemory()
        let runId = UUID()
        let sessionId = UUID()
        let squat = Exercise(name: "Barbell Back Squat", category: .strength, equipmentType: .barbell, movementPattern: .squat)
        let row = Exercise(name: "Machine Chest-Supported Row", category: .strength, equipmentType: .machine, movementPattern: .pullHorizontal)

        let set1 = LoggedSet(workoutSessionId: sessionId, exerciseId: squat.id, blockLabel: "D", exerciseOrder: 0, setNumber: 1, weightValue: 185, weightUnit: .lb, repsCompleted: 5, rpeActual: 7.5, isCompleted: true)
        let set2 = LoggedSet(workoutSessionId: sessionId, exerciseId: squat.id, blockLabel: "D", exerciseOrder: 0, setNumber: 2, weightValue: 205, weightUnit: .lb, repsCompleted: 5, rpeActual: 8.5, isCompleted: true)
        let set3 = LoggedSet(workoutSessionId: sessionId, exerciseId: row.id, blockLabel: "E", exerciseOrder: 0, setNumber: 1, weightValue: 120, weightUnit: .lb, repsCompleted: 10, isCompleted: true)

        let session = WorkoutSession(ownerUserId: UUID(), cycleRunId: runId, titleSnapshot: "Week 1 · Day 1", completedAt: Date())
        let detail = WorkoutSessionDetail(session: session, loggedSets: [set1, set2, set3])
        let summary = CycleSummaryDTO(
            cycleRunId: runId,
            cycleName: "GPP Phase 1",
            runNumber: 1,
            completedSessions: 11,
            plannedSessions: 9,
            totalVolumeKg: 4_850
        )
        return (container, summary, [detail], [squat, row], [set2.id: 0.68])
    }
}

#Preview("Dark Mode") {
    let (container, summary, sessions, exercises, vels) = CycleRunPreviewFactory.populated()
    NavigationStack {
        CycleRunSummaryView(
            summary: summary,
            previewSessions: sessions,
            previewExercises: exercises,
            previewVelocityBySetId: vels
        )
    }
    .environment(container)
    .preferredColorScheme(.dark)
}

#Preview("Empty State — Dark Mode") {
    let container = try! AppContainer.makeInMemory()
    let summary = CycleSummaryDTO(cycleRunId: UUID(), cycleName: "GPP Phase 1", runNumber: 1, completedSessions: 0, plannedSessions: 9, totalVolumeKg: 0)
    NavigationStack {
        CycleRunSummaryView(summary: summary, previewSessions: [], previewExercises: [])
    }
    .environment(container)
    .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type — Dark Mode") {
    let (container, summary, sessions, exercises, vels) = CycleRunPreviewFactory.populated()
    NavigationStack {
        CycleRunSummaryView(
            summary: summary,
            previewSessions: sessions,
            previewExercises: exercises,
            previewVelocityBySetId: vels
        )
    }
    .environment(container)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility1)
}
