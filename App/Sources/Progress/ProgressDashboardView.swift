import Charts
import Persistence
import SwiftUI
import TrainingCore

private enum HistoryTimeframe: String, CaseIterable, Identifiable {
    case sevenDays = "7D"
    case thirtyDays = "30D"
    case ninetyDays = "90D"
    case all = "All"

    var id: String { rawValue }

    var dayCount: Int? {
        switch self {
        case .sevenDays: 7
        case .thirtyDays: 30
        case .ninetyDays: 90
        case .all: nil
        }
    }
}

private struct SessionMonthGroup: Identifiable {
    let id: Date
    let title: String
    let sessions: [CompletedSessionSummary]
}

public struct ProgressDashboardView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var viewModel: ProgressViewModel?
    @State private var selectedTimeframe: HistoryTimeframe = .thirtyDays
    @State private var selectedChartDate: Date?
    @State private var searchText: String = ""
    private let usesPreviewData: Bool

    public init() {
        self.usesPreviewData = false
    }

    internal init(previewViewModel: ProgressViewModel) {
        self._viewModel = State(initialValue: previewViewModel)
        self.usesPreviewData = true
    }

    public var body: some View {
        Group {
            if let viewModel {
                content(for: viewModel)
            } else {
                ProgressView("Loading history…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .editorialAmbientBackground(accent: Theme.TabAccent.history)
            }
        }
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !usesPreviewData else { return }
            let unit = container.currentUser?.preferredWeightUnit ?? .lb
            if viewModel == nil {
                let vm = ProgressViewModel(
                    workoutRepository: container.workoutRepository,
                    programRepository: container.programRepository,
                    exerciseRepository: container.exerciseRepository,
                    vbtRecordingRepository: container.vbtRecordingRepository,
                    displayUnit: unit
                )
                viewModel = vm
                await vm.loadOverview()
            } else {
                viewModel?.displayUnit = unit
                await viewModel?.loadOverview()
            }
        }
    }

    // MARK: - Main Scroll Content

    @ViewBuilder
    private func content(for vm: ProgressViewModel) -> some View {
        let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let isSearching = !trimmedSearch.isEmpty
        let filteredSessions = sessions(in: selectedTimeframe, from: vm.completedSessions)
        let chronologicalSessions = filteredSessions.sorted { $0.performedAt < $1.performedAt }
        let filteredExercises = vm.exercises.filter { exercise in
            guard isSearching else { return true }
            return exercise.name.localizedCaseInsensitiveContains(trimmedSearch)
        }

        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                if !isSearching {
                    topHeader
                    timeframePicker

                    if let errorMessage = vm.errorMessage {
                        InlineBanner(
                            message: errorMessage,
                            systemImage: "exclamationmark.triangle.fill",
                            tone: .error,
                            retryTitle: "Retry"
                        ) {
                            Task { await vm.loadOverview() }
                        }
                    }

                    telemetryStrip(for: filteredSessions, vm: vm)
                    volumeTrendCard(chronologicalSessions: chronologicalSessions, vm: vm)

                    if !vm.activeRunSummaries.isEmpty {
                        activeCyclesCard(summaries: vm.activeRunSummaries, unit: vm.displayUnit)
                    }

                    if vm.completedSessions.isEmpty && vm.activeRunSummaries.isEmpty {
                        emptyHistoryCard
                    } else if !filteredSessions.isEmpty {
                        sessionFeedSection(sessions: filteredSessions, vm: vm)
                    }
                }

                exerciseProgressionSection(
                    exercises: filteredExercises,
                    searchText: trimmedSearch,
                    vm: vm
                )
            }
            .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.sm)
            .padding(.bottom, 108)
        }
        .editorialAmbientBackground(accent: Theme.TabAccent.history)
        .searchable(text: $searchText, prompt: "Inspect exercise trends")
        .refreshable {
            guard !usesPreviewData else { return }
            await vm.loadOverview()
        }
    }

    // MARK: - 1. Top Header & Timeframe Control

    private var topHeader: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text("TRAINING LOG")
                .font(.caption.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(Theme.TabAccent.history.primary)

            Text("History")
                .font(.title2.bold())
                .tracking(-0.3)
        }
    }

    private var timeframePicker: some View {
        HStack(spacing: Theme.Spacing.xs) {
            ForEach(HistoryTimeframe.allCases) { timeframe in
                let isSelected = selectedTimeframe == timeframe
                Button {
                    selectedChartDate = nil
                    if reduceMotion {
                        selectedTimeframe = timeframe
                    } else {
                        withAnimation(.snappy(duration: 0.25)) {
                            selectedTimeframe = timeframe
                        }
                    }
                } label: {
                    Text(timeframe.rawValue)
                        .font(.subheadline.monospacedDigit().weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(
                            isSelected ? Theme.Colors.surfaceCard : Color.clear,
                            in: Capsule()
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(Theme.Spacing.xs)
        .background(Theme.Colors.surfaceElevated, in: Capsule())
    }

    // MARK: - 2. Summary Micro-Telemetry Strip

    private func telemetryStrip(for filteredSessions: [CompletedSessionSummary], vm: ProgressViewModel) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.md), count: 3)
        let totalVolumeDisplay = filteredSessions.reduce(0.0) { partial, session in
            partial + WeightMath.fromKilograms(session.totalVolumeKg, to: vm.displayUnit)
        }
        let durations = filteredSessions.compactMap(\.durationMinutes)
        let avgDuration: Int? = durations.isEmpty ? nil : Int((Double(durations.reduce(0, +)) / Double(durations.count)).rounded())

        return LazyVGrid(columns: columns, spacing: Theme.Spacing.md) {
            telemetryTile(
                title: "Workouts",
                systemImage: "figure.strengthtraining.traditional",
                tint: Theme.Colors.optimal,
                value: "\(filteredSessions.count)",
                pill: selectedTimeframe.rawValue
            )

            telemetryTile(
                title: "Volume",
                systemImage: "scalemass.fill",
                tint: Theme.TabAccent.history.primary,
                value: formattedCompactNumber(totalVolumeDisplay),
                pill: vm.displayUnit.rawValue
            )

            if let avgDuration {
                telemetryTile(
                    title: "Duration",
                    systemImage: "clock.fill",
                    tint: Theme.Colors.recovery,
                    value: "\(avgDuration)m",
                    pill: "avg"
                )
            } else {
                telemetryTile(
                    title: "Cycles",
                    systemImage: "arrow.triangle.2.circlepath",
                    tint: Theme.Colors.recovery,
                    value: "\(vm.activeRunSummaries.count)",
                    pill: "active"
                )
            }
        }
    }

    private func telemetryTile(
        title: String,
        systemImage: String,
        tint: Color,
        value: String,
        pill: String
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.numericText())

            Text(pill)
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.sm)
                .padding(.vertical, Theme.Spacing.xs)
                .background(Theme.Colors.surfaceElevated, in: Capsule())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.md)
        .glassCard()
        .accessibilityElement(children: .combine)
    }

    // MARK: - 3. Swift Charts Progression Card

    private func volumeTrendCard(chronologicalSessions: [CompletedSessionSummary], vm: ProgressViewModel) -> some View {
        let selectedSession = nearestSession(to: selectedChartDate, in: chronologicalSessions)
        let totalVolume = chronologicalSessions.reduce(0.0) { partial, session in
            partial + WeightMath.fromKilograms(session.totalVolumeKg, to: vm.displayUnit)
        }

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text("Volume Trend")
                    .font(.headline)

                Spacer()

                if let selectedSession {
                    let vol = WeightMath.fromKilograms(selectedSession.totalVolumeKg, to: vm.displayUnit)
                    Text("\(selectedSession.performedAt.formatted(.dateTime.day().month(.abbreviated))) · \(formattedCompactNumber(vol)) \(vm.displayUnit.rawValue)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Theme.TabAccent.history.primary)
                } else {
                    Text("\(chronologicalSessions.count) sessions · \(formattedCompactNumber(totalVolume)) \(vm.displayUnit.rawValue)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            if chronologicalSessions.count >= 2 {
                Chart(chronologicalSessions) { session in
                    let volume = WeightMath.fromKilograms(session.totalVolumeKg, to: vm.displayUnit)

                    AreaMark(
                        x: .value("Date", session.performedAt),
                        y: .value("Volume", volume)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Theme.TabAccent.history.primary.opacity(0.32), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value("Date", session.performedAt),
                        y: .value("Volume", volume)
                    )
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Theme.TabAccent.history.gradient)

                    PointMark(
                        x: .value("Date", session.performedAt),
                        y: .value("Volume", volume)
                    )
                    .symbolSize(selectedSession?.id == session.id ? 64 : 28)
                    .foregroundStyle(selectedSession?.id == session.id ? Theme.Colors.optimal : Theme.TabAccent.history.primary)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(Theme.Colors.hairline)
                        AxisValueLabel()
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .chartXSelection(value: $selectedChartDate)
                .frame(height: 180)
            } else {
                HStack(spacing: Theme.Spacing.md) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Text("Log at least 2 sessions in this range to plot volume trends.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
                .padding(.horizontal, Theme.Spacing.md)
                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    // MARK: - 4. Active Cycle Runs

    private func activeCyclesCard(summaries: [CycleSummaryDTO], unit: WeightUnit) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("ACTIVE CYCLES")
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.xs)

            VStack(spacing: 0) {
                ForEach(Array(summaries.enumerated()), id: \.element.cycleRunId) { index, summary in
                    NavigationLink {
                        CycleRunSummaryView(summary: summary)
                    } label: {
                        activeCycleRow(summary: summary, unit: unit)
                    }
                    .buttonStyle(.plain)

                    if index < summaries.count - 1 {
                        Rectangle()
                            .fill(Theme.Colors.hairline)
                            .frame(height: 0.5)
                            .padding(.leading, Theme.Spacing.lg)
                    }
                }
            }
            .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        }
    }

    private func activeCycleRow(summary: CycleSummaryDTO, unit: WeightUnit) -> some View {
        let planned = max(1, summary.plannedSessions)
        let fraction = min(1.0, Double(summary.completedSessions) / Double(planned))
        let volume = WeightMath.fromKilograms(summary.totalVolumeKg, to: unit)

        return VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.sm) {
                Text(summary.cycleName)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                Text("Run #\(summary.runNumber)")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(Theme.TabAccent.history.primary)
                    .padding(.horizontal, Theme.Spacing.sm)
                    .padding(.vertical, Theme.Spacing.xs)
                    .background(Theme.TabAccent.history.tint, in: Capsule())

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }

            HStack(spacing: Theme.Spacing.sm) {
                let scheduledDone = min(summary.completedSessions, summary.plannedSessions)
                let extraCount = max(0, summary.completedSessions - summary.plannedSessions)

                Text("\(scheduledDone)/\(summary.plannedSessions) scheduled")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                if extraCount > 0 {
                    Text("+\(extraCount) extra")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Theme.Colors.violet)
                        .padding(.horizontal, Theme.Spacing.sm)
                        .padding(.vertical, 2)
                        .background(Theme.Colors.violetTint, in: Capsule())
                }

                Text("·")
                    .font(.caption)
                    .foregroundStyle(.tertiary)

                Text("\(formattedCompactNumber(volume)) \(unit.rawValue)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.Colors.surfaceElevated)
                    Capsule()
                        .fill(Theme.Colors.optimal)
                        .frame(width: max(6, proxy.size.width * fraction))
                }
            }
            .frame(height: 5)
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.md)
        .frame(minHeight: Theme.Layout.minTapTarget)
        .contentShape(Rectangle())
    }

    // MARK: - 5. Chronological Session Feed

    private func sessionFeedSection(sessions: [CompletedSessionSummary], vm: ProgressViewModel) -> some View {
        let groups = groupedByMonth(sessions)
        let summaryByRunId = Dictionary(uniqueKeysWithValues: vm.activeRunSummaries.map { ($0.cycleRunId, $0) })

        return VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    Text(group.title.uppercased())
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Theme.Spacing.xs)

                    VStack(spacing: 0) {
                        ForEach(Array(group.sessions.enumerated()), id: \.element.id) { index, session in
                            if let summary = summaryByRunId[session.cycleRunId] {
                                NavigationLink {
                                    CycleRunSummaryView(summary: summary)
                                } label: {
                                    sessionRow(session: session, unit: vm.displayUnit, showsChevron: true)
                                }
                                .buttonStyle(.plain)
                            } else {
                                sessionRow(session: session, unit: vm.displayUnit, showsChevron: false)
                            }

                            if index < group.sessions.count - 1 {
                                Rectangle()
                                    .fill(Theme.Colors.hairline)
                                    .frame(height: 0.5)
                                    .padding(.leading, Theme.Spacing.lg)
                            }
                        }
                    }
                    .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                }
            }
        }
    }

    private func sessionRow(session: CompletedSessionSummary, unit: WeightUnit, showsChevron: Bool) -> some View {
        let volume = WeightMath.fromKilograms(session.totalVolumeKg, to: unit)

        return HStack(spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs + 2) {
                Text(session.title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                HStack(spacing: Theme.Spacing.xs) {
                    Text(session.performedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)

                    if let duration = session.durationMinutes {
                        Text("·")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Text("\(duration)m")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: Theme.Spacing.xs + 2) {
                    sessionChip("\(session.completedSetCount) sets")
                    sessionChip("\(formattedCompactNumber(volume)) \(unit.rawValue)")
                    Text("Run #\(session.runNumber)")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Theme.Colors.optimal)
                        .padding(.horizontal, Theme.Spacing.sm)
                        .padding(.vertical, 3)
                        .background(Theme.Colors.optimalTint, in: Capsule())
                }
            }

            Spacer()

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.md)
        .frame(minHeight: Theme.Layout.minTapTarget)
        .contentShape(Rectangle())
    }

    private func sessionChip(_ label: String) -> some View {
        Text(label)
            .font(.caption2.monospacedDigit().weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, Theme.Spacing.sm)
            .padding(.vertical, 3)
            .background(Theme.Colors.surfaceElevated, in: Capsule())
    }

    // MARK: - 6. Empty State

    private var emptyHistoryCard: some View {
        ContentUnavailableView(
            "No Workouts Logged Yet",
            systemImage: "chart.bar.doc.horizontal",
            description: Text("Complete a session from Today to track volume trends and session history.")
        )
        .padding(.vertical, Theme.Spacing.xl)
        .frame(maxWidth: .infinity)
        .glassCard()
    }

    // MARK: - 7. Exercise Progression

    private func exerciseProgressionSection(
        exercises: [Exercise],
        searchText: String,
        vm: ProgressViewModel
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("EXERCISE PROGRESSION")
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.xs)

            if exercises.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .padding(.vertical, Theme.Spacing.lg)
                    .frame(maxWidth: .infinity)
                    .glassCard()
            } else {
                let displayed = Array(exercises.prefix(40))
                VStack(spacing: 0) {
                    ForEach(Array(displayed.enumerated()), id: \.element.id) { index, exercise in
                        NavigationLink {
                            ExerciseProgressView(exercise: exercise, viewModel: vm)
                        } label: {
                            HStack(spacing: Theme.Spacing.md) {
                                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                                    Text(exercise.name)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text("\(exercise.equipmentType.displayName) · \(exercise.category.displayName)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if exercise.defaultVbtMode != .none {
                                    Image(systemName: "speedometer")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Theme.Colors.accent)
                                        .padding(Theme.Spacing.xs + 2)
                                        .background(Theme.Colors.accentTint, in: Circle())
                                }

                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, Theme.Spacing.lg)
                            .padding(.vertical, Theme.Spacing.md)
                            .frame(minHeight: Theme.Layout.minTapTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < displayed.count - 1 {
                            Rectangle()
                                .fill(Theme.Colors.hairline)
                                .frame(height: 0.5)
                                .padding(.leading, Theme.Spacing.lg)
                        }
                    }
                }
                .glassCard()
            }
        }
    }

    // MARK: - Helpers

    private func sessions(
        in timeframe: HistoryTimeframe,
        from allSessions: [CompletedSessionSummary]
    ) -> [CompletedSessionSummary] {
        guard let days = timeframe.dayCount else { return allSessions }
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? .distantPast
        return allSessions.filter { $0.performedAt >= cutoff }
    }

    private func groupedByMonth(_ sessions: [CompletedSessionSummary]) -> [SessionMonthGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: sessions) { session in
            let comps = calendar.dateComponents([.year, .month], from: session.performedAt)
            return calendar.date(from: comps) ?? session.performedAt
        }
        return grouped
            .map { monthStart, items in
                SessionMonthGroup(
                    id: monthStart,
                    title: monthStart.formatted(.dateTime.month(.wide).year()),
                    sessions: items.sorted { $0.performedAt > $1.performedAt }
                )
            }
            .sorted { $0.id > $1.id }
    }

    private func nearestSession(
        to date: Date?,
        in sessions: [CompletedSessionSummary]
    ) -> CompletedSessionSummary? {
        guard let date else { return nil }
        return sessions.min {
            abs($0.performedAt.timeIntervalSince(date)) < abs($1.performedAt.timeIntervalSince(date))
        }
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
private enum ProgressDashboardPreviewFactory {
    static func populatedContainerAndVM() -> (AppContainer, ProgressViewModel) {
        let container = try! AppContainer.makeInMemory()
        let vm = ProgressViewModel(
            workoutRepository: container.workoutRepository,
            programRepository: container.programRepository,
            exerciseRepository: container.exerciseRepository,
            displayUnit: .lb
        )
        let runId = UUID()
        let now = Date()
        let cal = Calendar.current

        let runs = [
            CycleSummaryDTO(
                cycleRunId: runId,
                cycleName: "GPP Phase 1",
                runNumber: 2,
                completedSessions: 4,
                plannedSessions: 9,
                totalVolumeKg: 6_420
            )
        ]

        let sessions = [
            CompletedSessionSummary(
                id: UUID(),
                title: "Week 2 · Day 1 — Lower & Power",
                cycleName: "GPP Phase 1",
                runNumber: 2,
                cycleRunId: runId,
                performedAt: cal.date(byAdding: .day, value: -2, to: now) ?? now,
                completedAt: cal.date(byAdding: .minute, value: 54, to: cal.date(byAdding: .day, value: -2, to: now) ?? now) ?? now,
                durationMinutes: 54,
                completedSetCount: 18,
                totalVolumeKg: 1_840
            ),
            CompletedSessionSummary(
                id: UUID(),
                title: "Week 1 · Day 3 — Pull & Conditioning",
                cycleName: "GPP Phase 1",
                runNumber: 2,
                cycleRunId: runId,
                performedAt: cal.date(byAdding: .day, value: -5, to: now) ?? now,
                completedAt: cal.date(byAdding: .minute, value: 48, to: cal.date(byAdding: .day, value: -5, to: now) ?? now) ?? now,
                durationMinutes: 48,
                completedSetCount: 16,
                totalVolumeKg: 1_510
            ),
            CompletedSessionSummary(
                id: UUID(),
                title: "Week 1 · Day 2 — Olympic & Upper",
                cycleName: "GPP Phase 1",
                runNumber: 2,
                cycleRunId: runId,
                performedAt: cal.date(byAdding: .day, value: -8, to: now) ?? now,
                completedAt: cal.date(byAdding: .minute, value: 62, to: cal.date(byAdding: .day, value: -8, to: now) ?? now) ?? now,
                durationMinutes: 62,
                completedSetCount: 20,
                totalVolumeKg: 1_720
            ),
            CompletedSessionSummary(
                id: UUID(),
                title: "Week 1 · Day 1 — Squat & Row",
                cycleName: "GPP Phase 1",
                runNumber: 1,
                cycleRunId: runId,
                performedAt: cal.date(byAdding: .day, value: -34, to: now) ?? now,
                completedAt: cal.date(byAdding: .minute, value: 51, to: cal.date(byAdding: .day, value: -34, to: now) ?? now) ?? now,
                durationMinutes: 51,
                completedSetCount: 15,
                totalVolumeKg: 1_350
            )
        ]

        let exercises = [
            Exercise(
                name: "Barbell Back Squat",
                category: .strength,
                equipmentType: .barbell,
                movementPattern: .squat,
                defaultVbtMode: .barbellPlate,
                vbtProfile: .standardStrength
            ),
            Exercise(
                name: "Hang Power Clean",
                category: .power,
                equipmentType: .barbell,
                movementPattern: .olympic,
                defaultVbtMode: .barbellPlate,
                vbtProfile: .olympicPull
            ),
            Exercise(
                name: "DB Eccentric-Accentuated Single Arm Row",
                category: .strength,
                equipmentType: .dumbbellSingle,
                movementPattern: .pullHorizontal,
                isUnilateral: true,
                defaultVbtMode: .dumbbellPose,
                vbtProfile: .standardStrength
            )
        ]

        vm.loadPreviewData(activeRunSummaries: runs, completedSessions: sessions, exercises: exercises)
        return (container, vm)
    }

    static func emptyContainerAndVM() -> (AppContainer, ProgressViewModel) {
        let container = try! AppContainer.makeInMemory()
        let vm = ProgressViewModel(
            workoutRepository: container.workoutRepository,
            programRepository: container.programRepository,
            exerciseRepository: container.exerciseRepository,
            displayUnit: .lb
        )
        return (container, vm)
    }
}

#Preview("Dark Mode") {
    let (container, vm) = ProgressDashboardPreviewFactory.populatedContainerAndVM()
    NavigationStack {
        ProgressDashboardView(previewViewModel: vm)
    }
    .environment(container)
    .preferredColorScheme(.dark)
}

#Preview("Empty State — Dark Mode") {
    let (container, vm) = ProgressDashboardPreviewFactory.emptyContainerAndVM()
    NavigationStack {
        ProgressDashboardView(previewViewModel: vm)
    }
    .environment(container)
    .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type — Dark Mode") {
    let (container, vm) = ProgressDashboardPreviewFactory.populatedContainerAndVM()
    NavigationStack {
        ProgressDashboardView(previewViewModel: vm)
    }
    .environment(container)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility1)
}
