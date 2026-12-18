import SwiftUI
import TrainingCore

public struct CreateExerciseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let viewModel: ExerciseLibraryViewModel
    var onCreated: ((Exercise) -> Void)?

    @State private var name: String = ""
    @State private var category: ExerciseCategory = .strength
    @State private var equipmentType: EquipmentType = .barbell
    @State private var movementPattern: MovementPattern = .squat
    @State private var isUnilateral: Bool = false
    @State private var defaultMetric: MetricType = .reps
    @State private var defaultVbtMode: VBTMode = .barbellPlate
    @State private var vbtProfile: VBTProfile = .standardStrength
    @State private var notes: String = ""
    @State private var errorMessage: String?
    @State private var isSaving: Bool = false

    public init(viewModel: ExerciseLibraryViewModel, onCreated: ((Exercise) -> Void)? = nil) {
        self.viewModel = viewModel
        self.onCreated = onCreated
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSaveDisabled: Bool {
        trimmedName.isEmpty || isSaving
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    if let errorMessage {
                        InlineBanner(
                            message: errorMessage,
                            systemImage: "exclamationmark.triangle.fill",
                            tone: .error
                        )
                    }

                    identityCard
                    movementAndEquipmentCard
                    loggingModeCard
                    vbtTrackingCard
                    coachingNotesCard
                }
                .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
                .padding(.bottom, Theme.Spacing.xxl)
            }
            .editorialAmbientBackground(accent: Theme.TabAccent.exercises)
            .navigationTitle("New Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(.secondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        Text(isSaving ? "Saving…" : "Save")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(isSaveDisabled ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Theme.TabAccent.exercises.onPrimary))
                            .padding(.horizontal, Theme.Spacing.md)
                            .frame(minHeight: 34)
                            .background(
                                isSaveDisabled
                                    ? AnyShapeStyle(Theme.Colors.surfaceElevated)
                                    : AnyShapeStyle(Theme.TabAccent.exercises.gradient),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isSaveDisabled)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - 1. Identity Card

    private var identityCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            sectionHeader("IDENTITY", systemImage: "tag.fill")

            HStack(spacing: Theme.Spacing.md) {
                Image(systemName: categoryIcon(for: category))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.TabAccent.exercises.primary)
                    .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                    .background(Theme.TabAccent.exercises.tint, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

                TextField("e.g. Trap Bar Deadlift", text: $name)
                    .font(.body.weight(.semibold))
                    .autocorrectionDisabled()
                    .padding(.horizontal, Theme.Spacing.md)
                    .frame(minHeight: 46)
                    .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    // MARK: - 2. Movement & Equipment Card

    private var movementAndEquipmentCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            sectionHeader("MOVEMENT & EQUIPMENT", systemImage: "figure.strengthtraining.traditional")

            VStack(alignment: .leading, spacing: Theme.Spacing.xs + 2) {
                microLabel("CATEGORY")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(ExerciseCategory.allCases, id: \.self) { item in
                            selectionChip(
                                title: item.displayName,
                                isSelected: category == item
                            ) {
                                category = item
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: Theme.Spacing.xs + 2) {
                microLabel("EQUIPMENT")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(EquipmentType.allCases, id: \.self) { item in
                            selectionChip(
                                title: item.displayName,
                                isSelected: equipmentType == item
                            ) {
                                equipmentType = item
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: Theme.Spacing.xs + 2) {
                microLabel("MOVEMENT PATTERN")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(MovementPattern.allCases, id: \.self) { item in
                            selectionChip(
                                title: item.displayName,
                                isSelected: movementPattern == item
                            ) {
                                movementPattern = item
                            }
                        }
                    }
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    // MARK: - 3. Logging Mode Card

    private var loggingModeCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            sectionHeader("LOGGING MODE", systemImage: "list.bullet.clipboard")

            HStack(spacing: Theme.Spacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Unilateral (Left / Right)")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text("Track each limb independently")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle("Unilateral (Left / Right)", isOn: $isUnilateral)
                    .labelsHidden()
                    .tint(Theme.TabAccent.exercises.primary)
            }
            .padding(Theme.Spacing.md)
            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

            VStack(alignment: .leading, spacing: Theme.Spacing.xs + 2) {
                microLabel("DEFAULT METRIC")

                HStack(spacing: Theme.Spacing.xs) {
                    metricSegment(title: "Reps", systemImage: "repeat", metric: .reps)
                    metricSegment(title: "Duration", systemImage: "stopwatch.fill", metric: .duration)
                }
                .padding(Theme.Spacing.xs)
                .background(Theme.Colors.surfaceElevated, in: Capsule())

                Text("Timed holds & mobility show m:ss timers")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    // MARK: - 4. VBT Tracking Card

    private var vbtTrackingCard: some View {
        let isVbtEnabled = defaultVbtMode != .none

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.md) {
                Image(systemName: "video.badge.waveform")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isVbtEnabled ? Theme.TabAccent.exercises.primary : .secondary)
                    .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                    .background(
                        isVbtEnabled ? Theme.TabAccent.exercises.tint : Theme.Colors.surfaceElevated,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("Enable Velocity Tracking (VBT)")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Camera speed tracking for barbells, dumbbells, and jump power.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle("Enable Velocity Tracking", isOn: Binding(
                    get: { defaultVbtMode != .none },
                    set: { enabled in
                        let update = {
                            if enabled {
                                defaultVbtMode = .barbellPlate
                                if vbtProfile == .none {
                                    vbtProfile = .standardStrength
                                }
                            } else {
                                defaultVbtMode = .none
                                vbtProfile = .none
                            }
                        }
                        if reduceMotion {
                            update()
                        } else {
                            withAnimation(.snappy(duration: 0.25)) { update() }
                        }
                    }
                ))
                .labelsHidden()
                .tint(Theme.TabAccent.exercises.primary)
            }

            if isVbtEnabled {
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    microLabel("CAMERA TRACKING MODE")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.Spacing.sm) {
                            ForEach(VBTMode.allCases.filter { $0 != .none }, id: \.self) { mode in
                                selectionChip(
                                    title: mode.displayName,
                                    isSelected: defaultVbtMode == mode
                                ) {
                                    defaultVbtMode = mode
                                }
                            }
                        }
                    }

                    microLabel("VELOCITY PROFILE")
                        .padding(.top, Theme.Spacing.xs)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.Spacing.sm) {
                            ForEach([VBTProfile.standardStrength, .olympicPull, .jump], id: \.self) { profile in
                                selectionChip(
                                    title: profile.displayName,
                                    isSelected: vbtProfile == profile
                                ) {
                                    vbtProfile = profile
                                }
                            }
                        }
                    }
                }
                .padding(.top, Theme.Spacing.xs)
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    // MARK: - 5. Coaching Notes Card

    private var coachingNotesCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            sectionHeader("COACHING NOTES", systemImage: "text.quote")

            TextField("Key cues, setup notes, or safety tips…", text: $notes, axis: .vertical)
                .font(.body)
                .lineLimit(3...6)
                .padding(Theme.Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    // MARK: - Shared Helpers

    private func sectionHeader(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(Theme.Typography.sectionHeader)
            .tracking(0.8)
            .foregroundStyle(Theme.TabAccent.exercises.primary)
    }

    private func microLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption2.weight(.bold))
            .tracking(0.7)
            .foregroundStyle(.secondary)
    }

    private func selectionChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            if reduceMotion {
                action()
            } else {
                withAnimation(.snappy(duration: 0.2)) { action() }
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Theme.TabAccent.exercises.onPrimary : .primary)
                .lineLimit(1)
                .padding(.horizontal, Theme.Spacing.md)
                .frame(minHeight: 36)
                .background(
                    isSelected
                        ? AnyShapeStyle(Theme.TabAccent.exercises.gradient)
                        : AnyShapeStyle(Theme.Colors.surfaceElevated),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func metricSegment(title: String, systemImage: String, metric: MetricType) -> some View {
        let isSelected = defaultMetric == metric
        return Button {
            if reduceMotion {
                defaultMetric = metric
            } else {
                withAnimation(.snappy(duration: 0.2)) { defaultMetric = metric }
            }
        } label: {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Theme.TabAccent.exercises.onPrimary : .secondary)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(
                    isSelected
                        ? AnyShapeStyle(Theme.TabAccent.exercises.gradient)
                        : AnyShapeStyle(Color.clear),
                    in: Capsule()
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func categoryIcon(for category: ExerciseCategory) -> String {
        switch category {
        case .strength: "dumbbell.fill"
        case .power: "figure.strengthtraining.traditional"
        case .plyometric: "figure.jumprope"
        case .mobility: "figure.flexibility"
        case .isometric: "figure.core.training"
        case .conditioning: "flame.fill"
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let created = try await viewModel.createCustomExercise(
                name: name,
                category: category,
                equipmentType: equipmentType,
                movementPattern: movementPattern,
                isUnilateral: isUnilateral,
                defaultMetric: defaultMetric,
                defaultVbtMode: defaultVbtMode,
                vbtProfile: vbtProfile,
                notes: notes
            )
            onCreated?(created)
            dismiss()
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Previews

@MainActor
private struct CreateExercisePreviewHost: View {
    @State private var container: AppContainer?

    var body: some View {
        Group {
            if let container {
                CreateExerciseSheet(
                    viewModel: ExerciseLibraryViewModel(
                        exerciseRepository: container.exerciseRepository,
                        ownerUserId: container.currentUser?.id
                    )
                )
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Colors.surfaceBase)
            }
        }
        .task {
            let c = try! AppContainer.makeInMemory()
            await c.bootstrap()
            container = c
        }
    }
}

#Preview("Dark Mode") {
    CreateExercisePreviewHost()
        .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type — Dark Mode") {
    CreateExercisePreviewHost()
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility1)
}
