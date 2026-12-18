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
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Colors.surfaceBase)
            }
        }
        .navigationTitle(onSelect == nil ? "Exercises" : "Choose Exercise")
        .navigationBarTitleDisplayMode(.inline)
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

        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                if onSelect == nil {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text("LIBRARY")
                            .font(.caption.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.TabAccent.exercises.primary)
                        Text("Exercises")
                            .font(.title2.bold())
                            .tracking(-0.3)
                    }
                }

                filterBarSection(vm: vm)
                    .tint(Theme.TabAccent.exercises.primary)

                if vm.exercises.isEmpty && !vm.isLoading {
                    ContentUnavailableView.search(text: vm.searchText)
                        .padding(.vertical, Theme.Spacing.xl)
                        .frame(maxWidth: .infinity)
                        .glassCard()
                } else {
                    VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                        Text("\(vm.exercises.count) EXERCISES")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, Theme.Spacing.xs)

                        VStack(spacing: 0) {
                            ForEach(Array(vm.exercises.enumerated()), id: \.element.id) { index, exercise in
                                Button {
                                    if let onSelect {
                                        onSelect(exercise)
                                    } else {
                                        selectedExerciseForDetail = exercise
                                    }
                                } label: {
                                    ExerciseRowView(exercise: exercise)
                                }
                                .buttonStyle(.plain)

                                if index < vm.exercises.count - 1 {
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
            .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.sm)
            .padding(.bottom, Theme.Spacing.xxl)
        }
        .editorialAmbientBackground(accent: Theme.TabAccent.exercises)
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
                    Image(systemName: "plus")
                        .frame(minWidth: Theme.Layout.minTapTarget, minHeight: Theme.Layout.minTapTarget)
                }
                .accessibilityLabel("New Exercise")
            }
        }
        .sheet(isPresented: $isShowingCreateSheet) {
            CreateExerciseSheet(viewModel: vm) { created in
                if let onSelect {
                    onSelect(created)
                }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(item: $selectedExerciseForDetail) { exercise in
            ExerciseDetailSheet(exercise: exercise)
        }
    }

    private func filterBarSection(vm: ExerciseLibraryViewModel) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Spacing.sm) {
                Button {
                    withAnimation(.spring(duration: 0.3, bounce: 0)) {
                        vm.vbtOnly.toggle()
                    }
                } label: {
                    FilterChipLabel(
                        title: "VBT Ready",
                        systemImage: "video.badge.waveform",
                        isActive: vm.vbtOnly,
                        showsChevron: false
                    )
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
                    .padding(.horizontal, Theme.Spacing.sm)
                    .frame(minHeight: 36)
                }
            }
        }
    }
}

private struct ExerciseFilterKey: Equatable {
    let searchText: String
    let category: ExerciseCategory?
    let equipment: EquipmentType?
    let vbtOnly: Bool
}

private struct ExerciseRowView: View {
    let exercise: Exercise

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs + 2) {
                Text(exercise.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.xs + 2) {
                        metadataPill(exercise.equipmentType.displayName)
                        metadataPill(exercise.category.displayName)

                        if exercise.isUnilateral {
                            metadataPill("Unilateral")
                        }

                        if exercise.isCustom {
                            Text("Custom")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.Colors.moderate)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, Theme.Spacing.sm)
                                .padding(.vertical, 3)
                                .background(Theme.Colors.moderateTint, in: Capsule())
                        }

                        if exercise.defaultVbtMode != .none {
                            Label(exercise.vbtProfile.displayName, systemImage: "speedometer")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.TabAccent.exercises.primary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, Theme.Spacing.sm)
                                .padding(.vertical, 3)
                                .background(Theme.TabAccent.exercises.tint, in: Capsule())
                        }
                    }
                }
            }

            Spacer(minLength: Theme.Spacing.xs)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.md)
        .frame(minHeight: Theme.Layout.minTapTarget)
        .contentShape(Rectangle())
    }

    private func metadataPill(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, Theme.Spacing.sm)
            .padding(.vertical, 3)
            .background(Theme.Colors.surfaceElevated, in: Capsule())
    }
}

private struct ExerciseDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let exercise: Exercise

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    detailCard(title: "CLASSIFICATION") {
                        detailRow("Category", value: exercise.category.displayName)
                        hairlineDivider
                        detailRow("Equipment", value: exercise.equipmentType.displayName)
                        hairlineDivider
                        detailRow("Pattern", value: exercise.movementPattern.displayName)
                        hairlineDivider
                        detailRow("Unilateral", value: exercise.isUnilateral ? "Yes (Left / Right)" : "No")
                        hairlineDivider
                        detailRow("Default Metric", value: exercise.defaultMetric == .reps ? "Reps" : "Duration")
                    }

                    detailCard(title: "VELOCITY TRACKING") {
                        detailRow("Camera Mode", value: exercise.defaultVbtMode.displayName)
                        hairlineDivider
                        detailRow("Velocity Profile", value: exercise.vbtProfile.displayName)
                    }

                    if let notes = exercise.notes, !notes.isEmpty {
                        detailCard(title: "NOTES") {
                            Text(notes)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(Theme.Spacing.lg)
                        }
                    }
                }
                .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(Theme.Spacing.lg)
            }
            .background(Theme.Colors.surfaceBase)
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }

    private func detailCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.xs)

            VStack(spacing: 0) {
                content()
            }
            .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.card)
                    .stroke(Theme.Colors.hairline, lineWidth: 0.5)
            )
        }
    }

    private func detailRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.md)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(Theme.Colors.hairline)
            .frame(height: 0.5)
            .padding(.leading, Theme.Spacing.lg)
    }
}
