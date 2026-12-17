import Persistence
import SwiftUI
import TrainingCore

public struct TrainHomeView: View {
    @Environment(AppContainer.self) private var container

    @State private var activeRuns: [CycleRun] = []
    @State private var fullCyclesById: [UUID: FullCycleTemplate] = [:]
    @State private var standaloneSessions: [SessionTemplate] = []
    @State private var allCycles: [CycleTemplate] = []
    @State private var activeLaunch: WorkoutLaunchRequest?
    @State private var errorMessage: String?

    public init() {}

    public var body: some View {
        List {
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.subheadline)
                }
            }

            if activeRuns.isEmpty {
                Section("Active Cycle Run") {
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
                        } else {
                            Button("Load Sample GPP & Start Run #1") {
                                Task { await loadGPPAndStartRun() }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
            } else {
                ForEach(activeRuns) { run in
                    if let fullCycle = fullCyclesById[run.cycleTemplateId] {
                        Section {
                            ForEach(fullCycle.sessions, id: \.session.id) { fullSession in
                                Button {
                                    activeLaunch = WorkoutLaunchRequest(template: fullSession, cycleRun: run)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(fullSession.session.title)
                                                .font(.body.weight(.semibold))
                                            Text("\(fullSession.blocks.count) blocks")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Label("Start", systemImage: "play.circle.fill")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                    .padding(.vertical, 4)
                                }
                                .tint(.primary)
                            }
                        } header: {
                            HStack {
                                Text("\(fullCycle.cycle.name) · Run #\(run.runNumber)")
                                Spacer()
                            }
                        }
                    }
                }
            }

            Section("Quick Start") {
                Button {
                    activeLaunch = WorkoutLaunchRequest(template: nil, cycleRun: nil)
                } label: {
                    Label("Start Freestyle Workout", systemImage: "bolt.fill")
                        .font(.body.weight(.semibold))
                }

                ForEach(standaloneSessions) { standalone in
                    Button {
                        Task { await launchStandalone(standalone) }
                    } label: {
                        Label(standalone.title, systemImage: "doc.text.fill")
                    }
                    .tint(.primary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Train")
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

    private func load() async {
        do {
            async let runs = container.workoutRepository.fetchActiveCycleRuns()
            async let cycles = container.programRepository.fetchCycleTemplates()
            async let standalone = container.programRepository.fetchStandaloneSessionTemplates()

            let loadedRuns = try await runs
            let loadedCycles = try await cycles
            let loadedStandalone = try await standalone

            var map: [UUID: FullCycleTemplate] = [:]
            for run in loadedRuns {
                if let full = try await container.programRepository.fetchFullCycleTemplate(id: run.cycleTemplateId) {
                    map[run.cycleTemplateId] = full
                }
            }

            activeRuns = loadedRuns
            allCycles = loadedCycles
            fullCyclesById = map
            standaloneSessions = loadedStandalone
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startRun(for cycle: CycleTemplate) async {
        guard let user = container.currentUser else { return }
        do {
            _ = try await container.workoutRepository.startCycleRun(cycleTemplateId: cycle.id, ownerUserId: user.id)
            await load()
        } catch {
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
            errorMessage = error.localizedDescription
        }
    }

    private func launchStandalone(_ session: SessionTemplate) async {
        do {
            if let full = try await container.programRepository.fetchFullSessionTemplate(id: session.id) {
                activeLaunch = WorkoutLaunchRequest(template: full, cycleRun: nil)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct WorkoutLaunchRequest: Identifiable {
    let id = UUID()
    let template: FullSessionTemplate?
    let cycleRun: CycleRun?
}
