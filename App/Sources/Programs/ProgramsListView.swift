import Persistence
import SwiftUI
import TrainingCore
import UniformTypeIdentifiers

public struct ProgramsListView: View {
    @Environment(AppContainer.self) private var container
    @State private var viewModel: ProgramsViewModel?
    @State private var isShowingNewCycleSheet = false
    @State private var isShowingNewSessionSheet = false
    @State private var isShowingFileImporter = false
    @State private var bannerMessage: String?

    public init() {}

    public var body: some View {
        Group {
            if let viewModel {
                content(for: viewModel)
            } else {
                ProgressView("Loading programmes…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .editorialAmbientBackground(accent: Theme.TabAccent.programmes)
            }
        }
        .navigationTitle("Programmes")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if viewModel == nil, let user = container.currentUser {
                let vm = ProgramsViewModel(
                    programRepository: container.programRepository,
                    exerciseRepository: container.exerciseRepository,
                    workoutRepository: container.workoutRepository,
                    ownerUserId: user.id
                )
                viewModel = vm
                await vm.loadAll()
            }
        }
    }

    @ViewBuilder
    private func content(for vm: ProgramsViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text("PROGRAMMES")
                        .font(.caption.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.TabAccent.programmes.primary)
                    Text("Programmes")
                        .font(.title2.bold())
                        .tracking(-0.4)
                }

                if let bannerMessage {
                    InlineBanner(
                        message: bannerMessage,
                        systemImage: "checkmark.circle.fill",
                        tone: .info
                    )
                }

                if let errorMessage = vm.errorMessage {
                    InlineBanner(
                        message: errorMessage,
                        systemImage: "exclamationmark.triangle.fill",
                        tone: .error,
                        retryTitle: "Retry"
                    ) {
                        Task { await vm.loadAll() }
                    }
                }

                if !vm.activeRuns.isEmpty {
                    activeRunsSection(vm: vm)
                }

                cyclesSection(vm: vm)
                standaloneSessionsSection(vm: vm)
            }
            .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.sm)
            .padding(.bottom, Theme.Spacing.xxl)
        }
        .editorialAmbientBackground(accent: Theme.TabAccent.programmes)
        .refreshable {
            await vm.loadAll()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        isShowingNewCycleSheet = true
                    } label: {
                        Label("New Multi-Week Cycle", systemImage: "calendar.badge.plus")
                    }
                    Button {
                        isShowingNewSessionSheet = true
                    } label: {
                        Label("New Custom Session", systemImage: "doc.badge.plus")
                    }
                    Divider()
                    Button {
                        isShowingFileImporter = true
                    } label: {
                        Label("Import Cycle JSON…", systemImage: "square.and.arrow.down")
                    }
                    Button {
                        Task { await loadSampleGPP(vm) }
                    } label: {
                        Label("Load Sample GPP Week 1", systemImage: "sparkles")
                    }
                } label: {
                    Image(systemName: "plus")
                        .frame(minWidth: Theme.Layout.minTapTarget, minHeight: Theme.Layout.minTapTarget)
                }
                .accessibilityLabel("Add Programme")
            }
        }
        .sheet(isPresented: $isShowingNewCycleSheet) {
            CreateCycleSheet(viewModel: vm)
        }
        .sheet(isPresented: $isShowingNewSessionSheet) {
            CreateStandaloneSessionSheet(viewModel: vm)
        }
        .fileImporter(
            isPresented: $isShowingFileImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            Task { await handleImportResult(result, vm: vm) }
        }
    }

    // MARK: - Sections

    private func activeRunsSection(vm: ProgramsViewModel) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("ACTIVE CYCLE RUNS")
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.xs)

            VStack(spacing: 0) {
                ForEach(Array(vm.activeRuns.enumerated()), id: \.element.id) { index, run in
                    let title = vm.cycles.first(where: { $0.id == run.cycleTemplateId })?.name ?? "Training Cycle"
                    HStack(spacing: Theme.Spacing.md) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Text(title)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Run #\(run.runNumber) · Started \(run.startedAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text("Active")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.Colors.optimal)
                            .padding(.horizontal, Theme.Spacing.sm + 2)
                            .padding(.vertical, 4)
                            .background(Theme.Colors.optimalTint, in: Capsule())
                    }
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.vertical, Theme.Spacing.md)
                    .frame(minHeight: Theme.Layout.minTapTarget)

                    if index < vm.activeRuns.count - 1 {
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

    private func cyclesSection(vm: ProgramsViewModel) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("MULTI-WEEK CYCLES")
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.xs)

            if vm.cycles.isEmpty {
                ContentUnavailableView {
                    Label("No Cycles Yet", systemImage: "calendar.badge.plus")
                } description: {
                    Text("Create a custom multi-week block, import a JSON template, or load the sample GPP Week 1 cycle.")
                } actions: {
                    Button("Load Sample GPP Week 1") {
                        Task { await loadSampleGPP(vm) }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.vertical, Theme.Spacing.lg)
                .frame(maxWidth: .infinity)
                .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.card)
                        .stroke(Theme.Colors.hairline, lineWidth: 0.5)
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(vm.cycles.enumerated()), id: \.element.id) { index, cycle in
                        HStack(spacing: Theme.Spacing.md) {
                            NavigationLink {
                                CycleTemplateEditorView(cycleId: cycle.id, viewModel: vm)
                            } label: {
                                HStack(spacing: Theme.Spacing.sm) {
                                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                                        Text(cycle.name)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                        Text("\(cycle.weeksCount) weeks · \(cycle.daysPerWeek) days/week")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer(minLength: Theme.Spacing.sm)

                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                Task { await startRun(cycle, vm: vm) }
                            } label: {
                                Text("Start Run")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.TabAccent.programmes.onPrimary)
                                    .padding(.horizontal, Theme.Spacing.md)
                                    .frame(minHeight: 34)
                                    .background(Theme.TabAccent.programmes.gradient, in: Capsule())
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, Theme.Spacing.lg)
                        .padding(.vertical, Theme.Spacing.md)

                        if index < vm.cycles.count - 1 {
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

    private func standaloneSessionsSection(vm: ProgramsViewModel) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("STANDALONE CUSTOM SESSIONS")
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.xs)

            if vm.standaloneSessions.isEmpty {
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: "doc.badge.plus")
                        .foregroundStyle(.secondary)
                    Text("Use + to build a one-off custom workout.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Spacing.lg)
                .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.card)
                        .stroke(Theme.Colors.hairline, lineWidth: 0.5)
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(vm.standaloneSessions.enumerated()), id: \.element.id) { index, session in
                        NavigationLink {
                            SessionTemplateEditorView(
                                sessionId: session.id,
                                viewModel: vm,
                                onSave: { updated in
                                    try await vm.saveStandaloneSession(updated)
                                }
                            )
                        } label: {
                            HStack(spacing: Theme.Spacing.md) {
                                Text(session.title)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.primary)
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

                        if index < vm.standaloneSessions.count - 1 {
                            Rectangle()
                                .fill(Theme.Colors.hairline)
                                .frame(height: 0.5)
                                .padding(.leading, Theme.Spacing.lg)
                        }
                    }
                }
                .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.card)
                        .stroke(Theme.Colors.hairline, lineWidth: 0.5)
                )
            }
        }
    }

    // MARK: - Actions

    private func loadSampleGPP(_ vm: ProgramsViewModel) async {
        do {
            let imported = try await vm.importSampleGPPWeek1()
            withAnimation(.spring(duration: 0.3, bounce: 0)) {
                bannerMessage = "Loaded \"\(imported.name)\"."
            }
        } catch {
            vm.errorMessage = error.localizedDescription
        }
    }

    private func startRun(_ cycle: CycleTemplate, vm: ProgramsViewModel) async {
        do {
            let run = try await vm.startNewRun(cycleTemplateId: cycle.id)
            withAnimation(.spring(duration: 0.3, bounce: 0)) {
                bannerMessage = "Started \(cycle.name) — Run #\(run.runNumber)."
            }
        } catch {
            vm.errorMessage = error.localizedDescription
        }
    }

    private func handleImportResult(_ result: Result<[URL], any Error>, vm: ProgramsViewModel) async {
        do {
            guard let url = try result.get().first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let imported = try await vm.importCycleJSON(data)
            withAnimation(.spring(duration: 0.3, bounce: 0)) {
                bannerMessage = "Imported \"\(imported.name)\"."
            }
        } catch {
            vm.errorMessage = "Import failed: \(error.localizedDescription)"
        }
    }
}

private struct CreateCycleSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: ProgramsViewModel

    @State private var name = ""
    @State private var weeksCount = 3
    @State private var daysPerWeek = 3
    @State private var notes = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    if let errorMessage {
                        InlineBanner(message: errorMessage, systemImage: "exclamationmark.triangle.fill", tone: .error)
                    }

                    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                        Text("CYCLE DETAILS")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)

                        TextField("Name (e.g. GPP Block)", text: $name)
                            .padding(Theme.Spacing.md)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

                        Stepper("Weeks: \(weeksCount)", value: $weeksCount, in: 1...16)
                            .font(.subheadline.monospacedDigit())
                            .padding(Theme.Spacing.md)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

                        Stepper("Days per Week: \(daysPerWeek)", value: $daysPerWeek, in: 1...7)
                            .font(.subheadline.monospacedDigit())
                            .padding(Theme.Spacing.md)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

                        TextField("Optional goals or block notes", text: $notes, axis: .vertical)
                            .lineLimit(2...4)
                            .padding(Theme.Spacing.md)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    }
                    .padding(Theme.Spacing.lg)
                    .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                }
                .padding(Theme.Spacing.lg)
            }
            .editorialAmbientBackground(accent: Theme.TabAccent.programmes)
            .navigationTitle("New Cycle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        Task {
                            do {
                                _ = try await viewModel.createCycle(
                                    name: name,
                                    weeksCount: weeksCount,
                                    daysPerWeek: daysPerWeek,
                                    notes: notes.isEmpty ? nil : notes
                                )
                                dismiss()
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct CreateStandaloneSessionSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: ProgramsViewModel

    @State private var title = ""
    @State private var notes = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    if let errorMessage {
                        InlineBanner(message: errorMessage, systemImage: "exclamationmark.triangle.fill", tone: .error)
                    }

                    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                        Text("SESSION DETAILS")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)

                        TextField("Title (e.g. Upper Power Day)", text: $title)
                            .padding(Theme.Spacing.md)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

                        TextField("Optional notes", text: $notes, axis: .vertical)
                            .lineLimit(2...4)
                            .padding(Theme.Spacing.md)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    }
                    .padding(Theme.Spacing.lg)
                    .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                }
                .padding(Theme.Spacing.lg)
            }
            .editorialAmbientBackground(accent: Theme.TabAccent.programmes)
            .navigationTitle("New Custom Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        Task {
                            do {
                                _ = try await viewModel.createStandaloneSession(
                                    title: title,
                                    notes: notes.isEmpty ? nil : notes
                                )
                                dismiss()
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
