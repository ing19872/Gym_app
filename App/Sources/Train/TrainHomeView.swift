import Persistence
import SwiftUI
import TrainingCore

public struct TrainHomeView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeRuns: [CycleRun] = []
    @State private var fullCyclesById: [UUID: FullCycleTemplate] = [:]
    @State private var completedSessionsByRunId: [UUID: Int] = [:]
    @State private var standaloneSessions: [SessionTemplate] = []
    @State private var allCycles: [CycleTemplate] = []
    @State private var activeLaunch: WorkoutLaunchRequest?
    @State private var errorMessage: String?

    public init() {}

    private var primaryRun: CycleRun? { activeRuns.first }
    private var primaryCycle: FullCycleTemplate? {
        guard let run = primaryRun else { return nil }
        return fullCyclesById[run.cycleTemplateId]
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                topHeader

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

                if let run = primaryRun, let cycle = primaryCycle {
                    tripleArcHeroCard(run: run, fullCycle: cycle)
                    microTelemetryGrid(fullCycle: cycle)
                    activeRunsQueueSection
                } else {
                    emptyCycleCard
                }

                quickStartCard
            }
            .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.sm)
            .padding(.bottom, Theme.Spacing.xxl)
        }
        .editorialAmbientBackground(accent: Theme.TabAccent.today)
        .navigationTitle("Train")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
        .fullScreenCover(item: $activeLaunch, onDismiss: {
            Task { await load() }
        }) { request in
            ActiveWorkoutView(
                sessionTemplate: request.template,
                cycleRun: request.cycleRun
            )
        }
    }

    // MARK: - 1. Top Header

    private var topHeader: some View {
        HStack(alignment: .bottom, spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)).uppercased())
                    .font(.caption.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.TabAccent.today.primary)

                Text("Today")
                    .font(.title2.bold())
                    .tracking(-0.3)
            }

            Spacer()

            if let run = primaryRun {
                HStack(spacing: Theme.Spacing.xs + 2) {
                    Circle()
                        .fill(Theme.TabAccent.today.primary)
                        .frame(width: 6, height: 6)
                    Text("Run #\(run.runNumber)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, Theme.Spacing.md)
                .padding(.vertical, Theme.Spacing.xs + 2)
                .background(Theme.TabAccent.today.tint, in: Capsule())
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: - 2. Triple Thin-Stroke Arc Hero (Bevel Signature)

    private func tripleArcHeroCard(run: CycleRun, fullCycle: FullCycleTemplate) -> some View {
        let completedCount = completedSessionsByRunId[run.id] ?? 0
        let plannedCount = max(1, fullCycle.sessions.count)
        let cycleProgress = min(1.0, Double(completedCount) / Double(plannedCount))
        let cyclePct = Int((cycleProgress * 100.0).rounded())

        let daysPerWeek = max(1, fullCycle.cycle.daysPerWeek)
        let weekDone = completedCount % daysPerWeek
        let weekProgress = Double(weekDone) / Double(daysPerWeek)
        let weekRemaining = max(0, daysPerWeek - weekDone)

        let nextSession = nextScheduledSession(in: fullCycle, completedCount: completedCount)
        let nextBlocks = nextSession?.blocks.count ?? 0
        let blockProgress = min(1.0, Double(max(1, nextBlocks)) / 10.0)

        return HStack(spacing: Theme.Spacing.md) {
            TelemetryArcGauge(
                title: "Cycle",
                valueText: "\(cyclePct)%",
                subtitle: completedCount > 0 ? "On track" : "Ready",
                progress: max(0.06, cycleProgress),
                tint: Theme.Colors.optimal,
                reduceMotion: reduceMotion
            )

            TelemetryArcGauge(
                title: "Week",
                valueText: "\(weekDone)/\(daysPerWeek)",
                subtitle: "\(weekRemaining) left",
                progress: max(0.08, weekProgress),
                tint: Theme.Colors.recovery,
                reduceMotion: reduceMotion
            )

            TelemetryArcGauge(
                title: "Blocks",
                valueText: "\(nextBlocks)",
                subtitle: "Up next",
                progress: blockProgress,
                tint: Theme.Colors.moderate,
                reduceMotion: reduceMotion
            )
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, 20)
        .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card)
                .stroke(Theme.Colors.hairline, lineWidth: 0.5)
        )
    }

    // MARK: - 3. 2-Column Micro-Telemetry Grid

    private func microTelemetryGrid(fullCycle: FullCycleTemplate) -> some View {
        let columns = [
            GridItem(.flexible(), spacing: Theme.Spacing.md),
            GridItem(.flexible(), spacing: Theme.Spacing.md)
        ]

        return LazyVGrid(columns: columns, spacing: Theme.Spacing.md) {
            microTelemetryTile(
                symbol: "calendar.badge.clock",
                symbolTint: Theme.Colors.accent,
                label: "Active Programme",
                value: fullCycle.cycle.name,
                pillText: "\(fullCycle.cycle.weeksCount) wks"
            )

            microTelemetryTile(
                symbol: "square.stack.3d.up",
                symbolTint: Theme.Colors.recovery,
                label: "Standalone",
                value: "\(standaloneSessions.count)",
                pillText: standaloneSessions.isEmpty ? "none" : "ready"
            )
        }
    }

    private func microTelemetryTile(
        symbol: String,
        symbolTint: Color,
        label: String,
        value: String,
        pillText: String
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(symbolTint)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.title3.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(pillText)
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.sm)
                .padding(.vertical, Theme.Spacing.xs)
                .background(Theme.Colors.surfaceElevated, in: Capsule())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Theme.Spacing.lg)
        .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card)
                .stroke(Theme.Colors.hairline, lineWidth: 0.5)
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - 4. Quiet Session Queue (Bevel + Ladder Hybrid)

    private var activeRunsQueueSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            ForEach(activeRuns) { run in
                if let fullCycle = fullCyclesById[run.cycleTemplateId] {
                    cycleQueueCard(run: run, fullCycle: fullCycle)
                }
            }
        }
    }

    private func cycleQueueCard(run: CycleRun, fullCycle: FullCycleTemplate) -> some View {
        let completedCount = completedSessionsByRunId[run.id] ?? 0
        let featured = nextScheduledSession(in: fullCycle, completedCount: completedCount)
        let remaining = fullCycle.sessions.filter { $0.session.id != featured?.session.id }

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack {
                Text("\(fullCycle.cycle.name) · Run #\(run.runNumber)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(fullCycle.sessions.count) sessions")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if let featured {
                Button {
                    activeLaunch = WorkoutLaunchRequest(template: featured, cycleRun: run)
                } label: {
                    HStack(spacing: Theme.Spacing.md) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Text("UP NEXT")
                                .font(.caption2.weight(.bold))
                                .tracking(0.8)
                                .foregroundStyle(Theme.Colors.accent)

                            Text(featured.session.title)
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .lineLimit(2)

                            let exCount = featured.blocks.reduce(0) { $0 + $1.exercises.count }
                            Text("\(featured.blocks.count) blocks · \(exCount) exercises")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: Theme.Spacing.sm)

                        Text("Begin")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.TabAccent.today.onPrimary)
                            .padding(.horizontal, Theme.Spacing.lg)
                            .frame(minHeight: Theme.Layout.minTapTarget)
                            .background(Theme.TabAccent.today.gradient, in: Capsule())
                    }
                    .padding(Theme.Spacing.md)
                    .background(
                        Theme.Colors.surfaceElevated,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                    )
                }
                .buttonStyle(.plain)
            }

            if !remaining.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(remaining.enumerated()), id: \.element.session.id) { idx, fullSession in
                        if idx > 0 {
                            Divider()
                                .overlay(Theme.Colors.hairline)
                        }
                        Button {
                            activeLaunch = WorkoutLaunchRequest(template: fullSession, cycleRun: run)
                        } label: {
                            HStack(spacing: Theme.Spacing.md) {
                                Text(String(format: "%02d", idx + 2))
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24, alignment: .leading)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(fullSession.session.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text("\(fullSession.blocks.count) blocks")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                HStack(spacing: Theme.Spacing.xs) {
                                    Text("Begin")
                                        .font(.caption.weight(.semibold))
                                    Image(systemName: "chevron.right")
                                        .font(.caption2.weight(.semibold))
                                }
                                .foregroundStyle(.primary)
                                .padding(.horizontal, Theme.Spacing.md)
                                .padding(.vertical, Theme.Spacing.xs + 2)
                                .background(Theme.Colors.surfaceElevated, in: Capsule())
                            }
                            .frame(minHeight: Theme.Layout.minTapTarget)
                            .padding(.vertical, Theme.Spacing.xs)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    // MARK: - 5. Quick Start & Freestyle

    private var quickStartCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text("Quick Start")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                Button {
                    activeLaunch = WorkoutLaunchRequest(template: nil, cycleRun: nil)
                } label: {
                    HStack(spacing: Theme.Spacing.md) {
                        ZStack {
                            Circle()
                                .fill(Theme.Colors.surfaceElevated)
                                .frame(width: 32, height: 32)
                            Image(systemName: "bolt.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.TabAccent.today.primary)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Freestyle Session")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("Build as you train with full VBT tracking")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(minHeight: Theme.Layout.minTapTarget)
                    .padding(.vertical, Theme.Spacing.xs)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                ForEach(standaloneSessions) { standalone in
                    Divider()
                        .overlay(Theme.Colors.hairline)

                    Button {
                        Task { await launchStandalone(standalone) }
                    } label: {
                        HStack(spacing: Theme.Spacing.md) {
                            ZStack {
                                Circle()
                                    .fill(Theme.Colors.surfaceElevated)
                                    .frame(width: 32, height: 32)
                                Image(systemName: "doc.text.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }

                            Text(standalone.title)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .frame(minHeight: Theme.Layout.minTapTarget)
                        .padding(.vertical, Theme.Spacing.xs)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    // MARK: - Empty State

    private var emptyCycleCard: some View {
        ContentUnavailableView {
            Label("No Active Cycle Run", systemImage: "figure.strengthtraining.traditional")
        } description: {
            Text("Start a Cycle Run from one of your programmes, or launch a freestyle session right now.")
        } actions: {
            if let firstCycle = allCycles.first {
                Button("Start \(firstCycle.name) (Run #1)") {
                    Task { await startRun(for: firstCycle) }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                Button("Load Sample GPP & Start Run #1") {
                    Task { await loadGPPAndStartRun() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(maxWidth: .infinity)
        .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card)
                .stroke(Theme.Colors.hairline, lineWidth: 0.5)
        )
    }

    // MARK: - Data Loading & Actions (Preserved)

    private func nextScheduledSession(in fullCycle: FullCycleTemplate, completedCount: Int) -> FullSessionTemplate? {
        guard !fullCycle.sessions.isEmpty else { return nil }
        let idx = completedCount % fullCycle.sessions.count
        return fullCycle.sessions[idx]
    }

    private func load() async {
        do {
            async let runs = container.workoutRepository.fetchActiveCycleRuns()
            async let cycles = container.programRepository.fetchCycleTemplates()
            async let standalone = container.programRepository.fetchStandaloneSessionTemplates()

            let loadedRuns = try await runs
            let loadedCycles = try await cycles
            let loadedStandalone = try await standalone

            var map: [UUID: FullCycleTemplate] = [:]
            var completedMap: [UUID: Int] = [:]
            for run in loadedRuns {
                if let full = try await container.programRepository.fetchFullCycleTemplate(id: run.cycleTemplateId) {
                    map[run.cycleTemplateId] = full
                }
                let runSessions = try await container.workoutRepository.fetchSessions(cycleRunId: run.id)
                completedMap[run.id] = runSessions.filter { $0.session.completedAt != nil }.count
            }

            activeRuns = loadedRuns
            allCycles = loadedCycles
            fullCyclesById = map
            completedSessionsByRunId = completedMap
            standaloneSessions = loadedStandalone
            errorMessage = nil
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }

    private func startRun(for cycle: CycleTemplate) async {
        guard let user = container.currentUser else { return }
        do {
            _ = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
            await load()
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }

    private func loadGPPAndStartRun() async {
        guard let user = container.currentUser else { return }
        do {
            let data = try TemplateJSONCodec.loadBundledGPPWeek1Data()
            let cycle = try await TemplateJSONCodec.importCycle(
                from: data,
                ownerUserId: user.id,
                exerciseRepo: container.exerciseRepository,
                programRepo: container.programRepository
            )
            _ = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
            await load()
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }

    private func launchStandalone(_ session: SessionTemplate) async {
        do {
            if let full = try await container.programRepository.fetchFullSessionTemplate(id: session.id) {
                activeLaunch = WorkoutLaunchRequest(template: full, cycleRun: nil)
            }
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Thin-Stroke Telemetry Arc Gauge

private struct TelemetryArcGauge: View {
    let title: String
    let valueText: String
    let subtitle: String
    let progress: Double
    let tint: Color
    let reduceMotion: Bool

    var body: some View {
        VStack(spacing: Theme.Spacing.sm) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.09), lineWidth: 5)

                Circle()
                    .trim(from: 0, to: min(1.0, max(0.0, progress)))
                    .stroke(
                        tint,
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .snappy(duration: 0.45), value: progress)

                Text(valueText)
                    .font(.headline.monospacedDigit().bold())
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
                    .padding(.horizontal, Theme.Spacing.sm)
            }
            .frame(width: 72, height: 72)

            Text(subtitle)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct WorkoutLaunchRequest: Identifiable {
    let id = UUID()
    let template: FullSessionTemplate?
    let cycleRun: CycleRun?
}

// MARK: - Previews

@MainActor
private func makeTrainHomePreviewContainer() -> AppContainer {
    let container = try! AppContainer.makeInMemory()
    Task {
        await container.bootstrap()
        if let user = container.currentUser,
           let data = try? TemplateJSONCodec.loadBundledGPPWeek1Data(),
           let cycle = try? await TemplateJSONCodec.importCycle(
               from: data,
               ownerUserId: user.id,
               exerciseRepo: container.exerciseRepository,
               programRepo: container.programRepository
           ) {
            _ = try? await container.workoutRepository.startCycleRun(
                cycleTemplateId: cycle.id,
                ownerUserId: user.id
            )
        }
    }
    return container
}

#Preview("Light Mode") {
    NavigationStack {
        TrainHomeView()
            .environment(makeTrainHomePreviewContainer())
    }
}

#Preview("Dark Mode") {
    NavigationStack {
        TrainHomeView()
            .environment(makeTrainHomePreviewContainer())
    }
    .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type") {
    NavigationStack {
        TrainHomeView()
            .environment(makeTrainHomePreviewContainer())
    }
    .dynamicTypeSize(.accessibility1)
}
