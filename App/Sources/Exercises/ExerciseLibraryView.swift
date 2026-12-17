import SwiftUI
import TrainingCore

public struct ExerciseLibraryView: View {
    @Environment(AppContainer.self) private var container
    @State private var viewModel: ExerciseLibraryViewModel?
    @State private var isShowingCreateSheet = false
    @State private var selectedExerciseForDetail: Exercise?

    /// When provided, tapping a row selects that exercise (reused as a picker in Program Builder & Workout Logger).
    private let onSelect: ((Exercise) -> Void)?

    public init(onSelect: ((Exercise) -> Void)? = nil) {
        self.onSelect = onSelect
    }

    public var body: some View {
        Group {
            if let viewModel {
                content(for: viewModel)
            } else {
                ProgressView("Loading exercises…")
            }
        }
        .navigationTitle(onSelect == nil ? "Exercises" : "Choose Exercise")
        .task {
            if viewModel == nil {
                let vm = ExerciseLibraryViewModel(
                    exerciseRepository: container.exerciseRepository,
                    ownerUserId: container.currentUser?.id
                )
                viewModel = vm
                await vm.loadExercises()
            }
        }
    }

    @ViewBuilder
    private func content(for vm: ExerciseLibraryViewModel) -> some View {
        @Bindable var bindableVM = vm

        List {
            filterBarSection(vm: vm)

            if vm.exercises.isEmpty && !vm.isLoading {
                ContentUnavailableView.search(text: vm.searchText)
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(vm.exercises) { exercise in
                        Button {
                            if let onSelect {
                                onSelect(exercise)
                            } else {
                                selectedExerciseForDetail = exercise
                            }
                        } label: {
                            ExerciseRowView(exercise: exercise)
                        }
                        .tint(.primary)
                    }
                } header: {
                    Text("\(vm.exercises.count) exercises")
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $bindableVM.searchText, prompt: "Search movements (e.g. Clean, Squat)")
        .task(id: ExerciseFilterKey(
            searchText: vm.searchText,
            category: vm.selectedCategory,
            equipment: vm.selectedEquipment,
            vbtOnly: vm.vbtOnly
        )) {
            if !vm.searchText.isEmpty {
                try? await Task.sleep(for: .milliseconds(120))
                if Task.isCancelled { return }
            }
            await vm.loadExercises()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingCreateSheet = true
                } label: {
                    Label("New Exercise", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $isShowingCreateSheet) {
            CreateExerciseSheet(viewModel: vm) { created in
                if let onSelect {
                    onSelect(created)
                }
            }
        }
        .sheet(item: $selectedExerciseForDetail) { exercise in
            ExerciseDetailSheet(exercise: exercise)
        }
    }

    private func filterBarSection(vm: ExerciseLibraryViewModel) -> some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.spring(duration: 0.3, bounce: 0)) {
                            vm.vbtOnly.toggle()
                        }
                    } label: {
                        Label("VBT Ready", systemImage: "video.badge.waveform")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(vm.vbtOnly ? Color.accentColor : Color.secondary.opacity(0.14))
                            .foregroundStyle(vm.vbtOnly ? .white : .primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Menu {
                        Button("All Categories") { vm.selectedCategory = nil }
                        Divider()
                        ForEach(ExerciseCategory.allCases, id: \.self) { category in
                            Button(category.displayName) { vm.selectedCategory = category }
                        }
                    } label: {
                        FilterChipLabel(
                            title: vm.selectedCategory?.displayName ?? "Category",
                            isActive: vm.selectedCategory != nil
                        )
                    }

                    Menu {
                        Button("All Equipment") { vm.selectedEquipment = nil }
                        Divider()
                        ForEach(EquipmentType.allCases, id: \.self) { equipment in
                            Button(equipment.displayName) { vm.selectedEquipment = equipment }
                        }
                    } label: {
                        FilterChipLabel(
                            title: vm.selectedEquipment?.displayName ?? "Equipment",
                            isActive: vm.selectedEquipment != nil
                        )
                    }

                    if vm.hasActiveFilters {
                        Button("Clear") {
                            withAnimation(.spring(duration: 0.3, bounce: 0)) {
                                vm.clearFilters()
                            }
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        .listRowBackground(Color.clear)
    }
}

private struct ExerciseFilterKey: Equatable {
    let searchText: String
    let category: ExerciseCategory?
    let equipment: EquipmentType?
    let vbtOnly: Bool
}

private struct FilterChipLabel: View {
    let title: String
    let isActive: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.semibold))
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(isActive ? Color.accentColor : Color.secondary.opacity(0.14))
        .foregroundStyle(isActive ? .white : .primary)
        .clipShape(Capsule())
    }
}

private struct ExerciseRowView: View {
    let exercise: Exercise

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(exercise.name)
                    .font(.body.weight(.medium))
                Spacer(minLength: 8)
                if exercise.isCustom {
                    Text("Custom")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.16))
                        .foregroundStyle(.orange)
                        .clipShape(Capsule())
                }
            }

            HStack(spacing: 6) {
                Text(exercise.equipmentType.displayName)
                Text("·")
                Text(exercise.category.displayName)
                if exercise.isUnilateral {
                    Text("·")
                    Text("Unilateral")
                }
                if exercise.defaultVbtMode != .none {
                    Spacer(minLength: 4)
                    Label(exercise.vbtProfile.displayName, systemImage: "speedometer")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.14))
                        .foregroundStyle(Color.accentColor)
                        .clipShape(Capsule())
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

private struct ExerciseDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let exercise: Exercise

    var body: some View {
        NavigationStack {
            List {
                Section("Classification") {
                    LabeledContent("Category", value: exercise.category.displayName)
                    LabeledContent("Equipment", value: exercise.equipmentType.displayName)
                    LabeledContent("Pattern", value: exercise.movementPattern.displayName)
                    LabeledContent("Unilateral", value: exercise.isUnilateral ? "Yes (Left / Right)" : "No")
                    LabeledContent("Default Metric", value: exercise.defaultMetric == .reps ? "Reps" : "Duration")
                }

                Section("Velocity Tracking") {
                    LabeledContent("Camera Mode", value: exercise.defaultVbtMode.displayName)
                    LabeledContent("Velocity Profile", value: exercise.vbtProfile.displayName)
                }

                if let notes = exercise.notes, !notes.isEmpty {
                    Section("Notes") {
                        Text(notes)
                    }
                }
            }
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
