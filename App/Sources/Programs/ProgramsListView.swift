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
            }
        }
        .navigationTitle("Programmes")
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
        List {
            if let bannerMessage {
                Section {
                    Label(bannerMessage, systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                }
            }

            if let errorMessage = vm.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
            }

            if !vm.activeRuns.isEmpty {
                Section("Active Cycle Runs") {
                    ForEach(vm.activeRuns) { run in
                        let title = vm.cycles.first(where: { $0.id == run.cycleTemplateId })?.name ?? "Training Cycle"
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(title)
                                    .font(.headline)
                                Text("Run #\(run.runNumber) · Started \(run.startedAt.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("Active")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.green.opacity(0.16))
                                .foregroundStyle(.green)
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            Section("Multi-Week Cycles") {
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
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(vm.cycles) { cycle in
                        NavigationLink {
                            CycleTemplateEditorView(cycleId: cycle.id, viewModel: vm)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(cycle.name)
                                    .font(.headline)
                                Text("\(cycle.weeksCount) weeks · \(cycle.daysPerWeek) days/week")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Start Run") {
                                Task { await startRun(cycle, vm: vm) }
                            }
                            .tint(.accentColor)
                        }
                    }
                }
            }

            Section("Standalone Custom Sessions") {
                if vm.standaloneSessions.isEmpty {
                    Text("Use + to build a one-off custom workout.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(vm.standaloneSessions) { session in
                        NavigationLink {
                            SessionTemplateEditorView(
                                sessionId: session.id,
                                viewModel: vm,
                                onSave: { updated in
                                    try await vm.saveStandaloneSession(updated)
                                }
                            )
                        } label: {
                            Text(session.title)
                                .font(.body.weight(.medium))
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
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
                    Label("Add Programme", systemImage: "plus")
                }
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
            Form {
                Section("Cycle Details") {
                    TextField("Name (e.g. GPP Block)", text: $name)
                    Stepper("Weeks: \(weeksCount)", value: $weeksCount, in: 1...16)
                    Stepper("Days per Week: \(daysPerWeek)", value: $daysPerWeek, in: 1...7)
                }
                Section("Notes") {
                    TextField("Optional goals or block notes", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }
                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red).font(.footnote)
                    }
                }
            }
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
            Form {
                Section("Session Details") {
                    TextField("Title (e.g. Upper Power Day)", text: $title)
                    TextField("Optional notes", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }
                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red).font(.footnote)
                    }
                }
            }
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
    }
}
