import Persistence
import SwiftUI
import TrainingCore
import UniformTypeIdentifiers

public struct CycleTemplateEditorView: View {
    @Environment(AppContainer.self) private var container
    let cycleId: UUID
    let viewModel: ProgramsViewModel

    @State private var fullCycle: FullCycleTemplate?
    @State private var cycleName: String = ""
    @State private var weeksCount: Int = 3
    @State private var daysPerWeek: Int = 3
    @State private var cycleNotes: String = ""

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
            }
        }
        .navigationTitle(cycleName.isEmpty ? "Cycle" : cycleName)
        .navigationBarTitleDisplayMode(.inline)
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
        Form {
            if let statusBanner {
                Section {
                    Label(statusBanner, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.subheadline)
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.subheadline)
                }
            }

            Section("Cycle Settings") {
                TextField("Cycle Name", text: $cycleName)
                Stepper("Weeks: \(weeksCount)", value: $weeksCount, in: 1...16)
                Stepper("Days / Week: \(daysPerWeek)", value: $daysPerWeek, in: 1...7)
                TextField("Notes", text: $cycleNotes, axis: .vertical)
                    .lineLimit(2...4)

                Button("Save Cycle Settings") {
                    Task { await saveMetadata() }
                }
                .fontWeight(.semibold)
            }

            Section {
                Button {
                    Task { await startNewRun() }
                } label: {
                    Label("Start New Cycle Run", systemImage: "play.fill")
                        .fontWeight(.semibold)
                }
                Button {
                    Task { await prepareExport() }
                } label: {
                    Label("Export Cycle as JSON", systemImage: "square.and.arrow.up")
                }
            }

            ForEach(1...max(1, weeksCount), id: \.self) { week in
                let weekSessions = bundle.sessions
                    .filter { $0.session.weekNumber == week }
                    .sorted { ($0.session.dayNumber ?? 0) < ($1.session.dayNumber ?? 0) }

                Section {
                    if weekSessions.isEmpty {
                        Text("No sessions in Week \(week) yet.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(weekSessions, id: \.session.id) { fullSession in
                            NavigationLink {
                                SessionTemplateEditorView(
                                    sessionId: fullSession.session.id,
                                    viewModel: viewModel,
                                    onSave: { updatedSession in
                                        try await saveUpdatedSession(updatedSession)
                                    }
                                )
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(fullSession.session.title)
                                        .font(.body.weight(.medium))
                                    Text("\(fullSession.blocks.count) blocks")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    Button {
                        Task { await addDay(toWeek: week) }
                    } label: {
                        Label("Add Day to Week \(week)", systemImage: "plus.circle")
                    }

                    if !weekSessions.isEmpty && week < weeksCount {
                        Button {
                            Task { await duplicateWeek(from: week, to: week + 1) }
                        } label: {
                            Label("Duplicate Week \(week) → Week \(week + 1)", systemImage: "doc.on.doc")
                        }
                    }
                } header: {
                    Text("Week \(week)")
                }
            }
        }
    }

    private func reload() async {
        do {
            guard let loaded = try await viewModel.loadFullCycle(id: cycleId) else { return }
            fullCycle = loaded
            cycleName = loaded.cycle.name
            weeksCount = loaded.cycle.weeksCount
            daysPerWeek = loaded.cycle.daysPerWeek
            cycleNotes = loaded.cycle.notes ?? ""
            errorMessage = nil
        } catch {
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
