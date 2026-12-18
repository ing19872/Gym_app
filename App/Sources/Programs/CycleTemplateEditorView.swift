import Persistence
import SwiftUI
import TrainingCore
import UniformTypeIdentifiers

public struct CycleTemplateEditorView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let cycleId: UUID
    let viewModel: ProgramsViewModel

    @State private var fullCycle: FullCycleTemplate?
    @State private var cycleName: String = ""
    @State private var weeksCount: Int = 3
    @State private var daysPerWeek: Int = 3
    @State private var cycleNotes: String = ""
    @State private var selectedWeek: Int = 1
    @State private var isSettingsExpanded: Bool = true

    @State private var exportDocument: JSONFileDocument?
    @State private var isExportingJSON = false
    @State private var statusBanner: String?
    @State private var errorMessage: String?

    public init(cycleId: UUID, viewModel: ProgramsViewModel) {
        self.cycleId = cycleId
        self.viewModel = viewModel
    }

    public var body: some View {
        Group {
            if let fullCycle {
                editorForm(for: fullCycle)
            } else {
                ProgressView("Loading cycle…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .editorialAmbientBackground(accent: Theme.TabAccent.programmes)
            }
        }
        .navigationTitle(cycleName.isEmpty ? "Cycle" : cycleName)
        .navigationBarTitleDisplayMode(.inline)
        .hidesFloatingTabBar()
        .task { await reload() }
        .fileExporter(
            isPresented: $isExportingJSON,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "\(cycleName.isEmpty ? "cycle" : cycleName).json"
        ) { result in
            if case .failure(let error) = result {
                errorMessage = "Export failed: \(error.localizedDescription)"
            }
        }
    }

    @ViewBuilder
    private func editorForm(for bundle: FullCycleTemplate) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                if let statusBanner {
                    InlineBanner(
                        message: statusBanner,
                        systemImage: "checkmark.circle.fill",
                        tone: .info
                    )
                }

                if let errorMessage {
                    InlineBanner(
                        message: errorMessage,
                        systemImage: "exclamationmark.triangle.fill",
                        tone: .error
                    )
                }

                // Collapsible Cycle Settings Card
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    Button {
                        if reduceMotion {
                            isSettingsExpanded.toggle()
                        } else {
                            withAnimation(.snappy(duration: 0.25)) {
                                isSettingsExpanded.toggle()
                            }
                        }
                    } label: {
                        HStack(spacing: Theme.Spacing.sm) {
                            Label("CYCLE SETTINGS", systemImage: "slider.horizontal.3")
                                .font(.caption2.weight(.semibold))
                                .tracking(0.8)
                                .foregroundStyle(Theme.TabAccent.programmes.primary)

                            Spacer()

                            if !isSettingsExpanded {
                                Text("\(weeksCount)w · \(daysPerWeek)d/wk")
                                    .font(.caption.monospacedDigit().weight(.medium))
                                    .foregroundStyle(.secondary)
                            }

                            Image(systemName: isSettingsExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.tertiary)
                        }
                        .frame(minHeight: Theme.Layout.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isSettingsExpanded {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Text("CYCLE NAME")
                                .font(.caption2.weight(.semibold))
                                .tracking(0.8)
                                .foregroundStyle(.secondary)
                            TextField("Cycle Name", text: $cycleName)
                                .font(.body.weight(.medium))
                                .padding(Theme.Spacing.md)
                                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        }

                        Stepper("Weeks: \(weeksCount)", value: $weeksCount, in: 1...16)
                            .font(.subheadline.monospacedDigit().weight(.medium))
                            .fontDesign(.rounded)
                            .padding(Theme.Spacing.md)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

                        Stepper("Days / Week: \(daysPerWeek)", value: $daysPerWeek, in: 1...7)
                            .font(.subheadline.monospacedDigit().weight(.medium))
                            .fontDesign(.rounded)
                            .padding(Theme.Spacing.md)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Text("NOTES")
                                .font(.caption2.weight(.semibold))
                                .tracking(0.8)
                                .foregroundStyle(.secondary)
                            TextField("Notes", text: $cycleNotes, axis: .vertical)
                                .lineLimit(2...4)
                                .padding(Theme.Spacing.md)
                                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        }

                        Button {
                            Task { await saveMetadata() }
                        } label: {
                            Text("Save Cycle Settings")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.TabAccent.programmes.onPrimary)
                                .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                                .background(Theme.TabAccent.programmes.gradient, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(Theme.Spacing.lg)
                .glassCard()

                // Quick Actions Card
                VStack(spacing: Theme.Spacing.sm) {
                    Button {
                        Task { await startNewRun() }
                    } label: {
                        Label("Start New Cycle Run", systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                            .background(Theme.Colors.optimalGradient, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await prepareExport() }
                    } label: {
                        Label("Export Cycle as JSON", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    }
                    .buttonStyle(.plain)
                }
                .padding(Theme.Spacing.lg)
                .glassCard()

                // Week Stepper Navigator + Focused Week Card
                let totalWeeks = max(1, weeksCount)
                let clampedWeek = min(max(1, selectedWeek), totalWeeks)

                if totalWeeks > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.Spacing.sm) {
                            ForEach(1...totalWeeks, id: \.self) { week in
                                let isSelected = week == clampedWeek
                                Button {
                                    if reduceMotion {
                                        selectedWeek = week
                                    } else {
                                        withAnimation(.snappy(duration: 0.25)) {
                                            selectedWeek = week
                                        }
                                    }
                                } label: {
                                    Text("Week \(week)")
                                        .font(.subheadline.monospacedDigit().weight(isSelected ? .bold : .semibold))
                                        .fontDesign(.rounded)
                                        .foregroundStyle(isSelected ? Theme.TabAccent.programmes.onPrimary : .secondary)
                                        .padding(.horizontal, Theme.Spacing.md)
                                        .frame(minHeight: 36)
                                        .background(
                                            isSelected
                                                ? AnyShapeStyle(Theme.TabAccent.programmes.gradient)
                                                : AnyShapeStyle(Theme.Colors.surfaceElevated),
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                weekCard(week: clampedWeek, bundle: bundle)

                if totalWeeks > 1 {
                    HStack(spacing: Theme.Spacing.md) {
                        Button {
                            guard clampedWeek > 1 else { return }
                            selectedWeek = clampedWeek - 1
                        } label: {
                            Label("Previous Week", systemImage: "chevron.left")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(clampedWeek > 1 ? .primary : .tertiary)
                                .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                                .background(Theme.Colors.surfaceElevated.opacity(clampedWeek > 1 ? 1 : 0.45), in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        }
                        .buttonStyle(.plain)
                        .disabled(clampedWeek <= 1)

                        Button {
                            guard clampedWeek < totalWeeks else { return }
                            selectedWeek = clampedWeek + 1
                        } label: {
                            HStack(spacing: Theme.Spacing.xs) {
                                Text("Next Week")
                                Image(systemName: "chevron.right")
                            }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(clampedWeek < totalWeeks ? Theme.TabAccent.programmes.onPrimary : .secondary)
                            .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                            .background(
                                clampedWeek < totalWeeks
                                    ? AnyShapeStyle(Theme.TabAccent.programmes.gradient)
                                    : AnyShapeStyle(Theme.Colors.surfaceElevated.opacity(0.45)),
                                in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(clampedWeek >= totalWeeks)
                    }
                }
            }
            .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)
            .padding(.bottom, Theme.Spacing.xxl)
        }
        .editorialAmbientBackground(accent: Theme.TabAccent.programmes)
    }

    @ViewBuilder
    private func weekCard(week: Int, bundle: FullCycleTemplate) -> some View {
        let weekSessions = bundle.sessions
            .filter { $0.session.weekNumber == week }
            .sorted { ($0.session.dayNumber ?? 0) < ($1.session.dayNumber ?? 0) }

        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("WEEK \(week)")
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.xs)

            VStack(spacing: 0) {
                if weekSessions.isEmpty {
                    Text("No sessions in Week \(week) yet.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Spacing.lg)
                } else {
                    ForEach(Array(weekSessions.enumerated()), id: \.element.session.id) { index, fullSession in
                        NavigationLink {
                            SessionTemplateEditorView(
                                sessionId: fullSession.session.id,
                                viewModel: viewModel,
                                onSave: { updatedSession in
                                    try await saveUpdatedSession(updatedSession)
                                }
                            )
                        } label: {
                            HStack(spacing: Theme.Spacing.md) {
                                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                                    Text(fullSession.session.title)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("\(fullSession.blocks.count) blocks")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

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

                        if index < weekSessions.count - 1 {
                            Rectangle()
                                .fill(Theme.Colors.hairline)
                                .frame(height: 0.5)
                                .padding(.leading, Theme.Spacing.lg)
                        }
                    }
                }

                Rectangle()
                    .fill(Theme.Colors.hairline)
                    .frame(height: 0.5)

                VStack(spacing: Theme.Spacing.sm) {
                    Button {
                        Task { await addDay(toWeek: week) }
                    } label: {
                        Label("Add Day to Week \(week)", systemImage: "plus.circle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.Colors.accent)
                            .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    }
                    .buttonStyle(.plain)

                    if !weekSessions.isEmpty && week < weeksCount {
                        Button {
                            Task { await duplicateWeek(from: week, to: week + 1) }
                        } label: {
                            Label("Duplicate Week \(week) → Week \(week + 1)", systemImage: "doc.on.doc")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(Theme.Spacing.md)
            }
            .glassCard()
        }
    }

    // MARK: - Actions (Preserved)

    private func reload() async {
        let isInitialLoad = fullCycle == nil
        do {
            guard let loaded = try await viewModel.loadFullCycle(id: cycleId) else { return }
            fullCycle = loaded
            cycleName = loaded.cycle.name
            weeksCount = loaded.cycle.weeksCount
            daysPerWeek = loaded.cycle.daysPerWeek
            cycleNotes = loaded.cycle.notes ?? ""
            if isInitialLoad {
                isSettingsExpanded = loaded.sessions.isEmpty
            }
            errorMessage = nil
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }

    private func mergedCycle(from current: CycleTemplate) -> CycleTemplate {
        var updated = current
        let trimmedName = cycleName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty {
            updated.name = trimmedName
        }
        updated.weeksCount = weeksCount
        updated.daysPerWeek = daysPerWeek
        let trimmedNotes = cycleNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
        return updated
    }

    private func saveMetadata() async {
        guard let current = fullCycle else { return }
        let trimmed = cycleName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = ProgramsError.emptyName.localizedDescription
            return
        }
        let updatedCycle = mergedCycle(from: current.cycle)

        do {
            try await viewModel.saveCycle(FullCycleTemplate(cycle: updatedCycle, sessions: current.sessions))
            await reload()
            statusBanner = "Saved cycle settings."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveUpdatedSession(_ updatedSession: FullSessionTemplate) async throws {
        guard let current = fullCycle else { return }
        var sessions = current.sessions
        if let idx = sessions.firstIndex(where: { $0.session.id == updatedSession.session.id }) {
            sessions[idx] = updatedSession
        } else {
            sessions.append(updatedSession)
        }
        try await viewModel.saveCycle(FullCycleTemplate(cycle: mergedCycle(from: current.cycle), sessions: sessions))
        await reload()
    }

    private func addDay(toWeek week: Int) async {
        guard let current = fullCycle, let user = container.currentUser else { return }
        let existingDays = current.sessions.filter { $0.session.weekNumber == week }.compactMap(\.session.dayNumber)
        let nextDay = (existingDays.max() ?? 0) + 1
        let now = Date()
        let newSession = SessionTemplate(
            ownerUserId: user.id,
            cycleTemplateId: current.cycle.id,
            weekNumber: week,
            dayNumber: nextDay,
            title: "Week \(week) · Day \(nextDay)",
            createdAt: now,
            updatedAt: now
        )
        var sessions = current.sessions
        sessions.append(FullSessionTemplate(session: newSession, blocks: []))
        do {
            try await viewModel.saveCycle(FullCycleTemplate(cycle: mergedCycle(from: current.cycle), sessions: sessions))
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func duplicateWeek(from source: Int, to target: Int) async {
        do {
            if let current = fullCycle {
                try await viewModel.saveCycle(FullCycleTemplate(cycle: mergedCycle(from: current.cycle), sessions: current.sessions))
            }
            try await viewModel.duplicateWeek(cycleId: cycleId, sourceWeek: source, targetWeek: target)
            await reload()
            statusBanner = "Duplicated Week \(source) into Week \(target)."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startNewRun() async {
        do {
            let run = try await viewModel.startNewRun(cycleTemplateId: cycleId)
            statusBanner = "Started Run #\(run.runNumber)!"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func prepareExport() async {
        do {
            let data = try await viewModel.exportCycleJSON(cycleId: cycleId)
            exportDocument = JSONFileDocument(data: data)
            isExportingJSON = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Previews

@MainActor
private struct CycleEditorPreviewHost: View {
    @State private var container: AppContainer?
    @State private var cycleId: UUID?
    @State private var vm: ProgramsViewModel?

    var body: some View {
        NavigationStack {
            if let container, let cycleId, let vm {
                CycleTemplateEditorView(cycleId: cycleId, viewModel: vm)
                    .environment(container)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Colors.surfaceBase)
            }
        }
        .task {
            let c = try! AppContainer.makeInMemory()
            await c.bootstrap()
            if let user = c.currentUser {
                let programsVM = ProgramsViewModel(
                    programRepository: c.programRepository,
                    exerciseRepository: c.exerciseRepository,
                    workoutRepository: c.workoutRepository,
                    ownerUserId: user.id
                )
                if let data = try? TemplateJSONCodec.loadBundledGPPWeek1Data(),
                   let cycle = try? await TemplateJSONCodec.importCycle(
                       from: data,
                       ownerUserId: user.id,
                       exerciseRepo: c.exerciseRepository,
                       programRepo: c.programRepository
                   ) {
                    cycleId = cycle.id
                }
                vm = programsVM
            }
            container = c
        }
    }
}

#Preview("Cycle Editor — Dark Mode") {
    CycleEditorPreviewHost()
        .preferredColorScheme(.dark)
}

#Preview("Cycle Editor — Large Dynamic Type") {
    CycleEditorPreviewHost()
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility1)
}
