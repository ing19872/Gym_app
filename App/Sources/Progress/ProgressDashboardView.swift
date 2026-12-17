import SwiftUI
import TrainingCore

public struct ProgressDashboardView: View {
    @Environment(AppContainer.self) private var container
    @State private var viewModel: ProgressViewModel?
    @State private var searchText: String = ""

    public init() {}

    public var body: some View {
        Group {
            if let viewModel {
                content(for: viewModel)
            } else {
                ProgressView("Loading progress…")
            }
        }
        .navigationTitle("Progress")
        .task {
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

    @ViewBuilder
    private func content(for vm: ProgressViewModel) -> some View {
        let filteredExercises = vm.exercises.filter { exercise in
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return true }
            return exercise.name.localizedCaseInsensitiveContains(trimmed)
        }

        List {
            if !vm.activeRunSummaries.isEmpty {
                Section("Active Cycle Runs") {
                    ForEach(vm.activeRunSummaries, id: \.cycleRunId) { summary in
                        NavigationLink {
                            CycleRunSummaryView(summary: summary)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(summary.cycleName)
                                        .font(.headline)
                                    Spacer()
                                    Text("Run #\(summary.runNumber)")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.accentColor.opacity(0.14))
                                        .foregroundStyle(Color.accentColor)
                                        .clipShape(Capsule())
                                }
                                Text("Planned sessions: \(summary.plannedSessions)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }

            Section("Exercise Progression") {
                ForEach(filteredExercises.prefix(40)) { exercise in
                    NavigationLink {
                        ExerciseProgressView(exercise: exercise, viewModel: vm)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.name)
                                    .font(.body.weight(.medium))
                                Text("\(exercise.equipmentType.displayName) · \(exercise.category.displayName)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if exercise.defaultVbtMode != .none {
                                Image(systemName: "speedometer")
                                    .font(.caption)
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $searchText, prompt: "Inspect exercise trends")
        .refreshable { await vm.loadOverview() }
    }
}
