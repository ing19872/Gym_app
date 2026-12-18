import Persistence
import SwiftUI
import TrainingCore
#if canImport(UserNotifications)
@preconcurrency import UserNotifications
#endif

private enum KeypadField: Hashable {
    case weight
    case reps
    case rpe
    case boxHeight
}

private struct KeypadTarget: Identifiable {
    let id = UUID()
    let setId: UUID
    let field: KeypadField
    let title: String
    let subtitle: String
    let allowsDecimal: Bool
    let initialValue: Double?
    let quickStep: Double
    let unitSuffix: String?
    let weightUnit: WeightUnit
}

private struct ExerciseHistoryTarget: Identifiable {
    let id = UUID()
    let exercise: Exercise
    let displayUnit: WeightUnit
}

private struct TimerCompletionToast: Equatable {
    let title: String
    let seconds: Int
}

public struct ActiveWorkoutView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let sessionTemplate: FullSessionTemplate?
    let cycleRun: CycleRun?
    private let initialRestTimerSeconds: Int

    @State private var viewModel: ActiveWorkoutViewModel?
    @State private var currentBlockIndex: Int = 0
    @State private var isShowingExercisePicker = false
    @State private var skipTarget: ActiveExerciseGroup?
    @State private var vbtTarget: (set: LoggedSet, exercise: Exercise)?
    @State private var replayReviewTarget: PostSetVBTReviewViewModel?
    @State private var historyTarget: ExerciseHistoryTarget?
    @State private var completedSummary: SessionSummaryData?
    @State private var keypadTarget: KeypadTarget?
    @State private var heightEnabledSlots: Set<ExerciseSlotKey> = []
    @State private var weightOverrideSlots: [ExerciseSlotKey: Bool] = [:]
    @State private var rpeOverrideSlots: [ExerciseSlotKey: Bool] = [:]

    // Session elapsed timer & built-in hold/rest countdown timer
    @State private var sessionStartDate: Date = Date()
    @State private var timerRemainingSeconds: Int = 0
    @State private var timerTotalSeconds: Int = 0
    @State private var activeTimerTitle: String = "Rest"
    @State private var completedTimerToast: TimerCompletionToast?
    @State private var timerTask: Task<Void, Never>?
    @State private var activeTimerRunId: UUID = UUID()
    @State private var hapticCounter: Int = 0
    @State private var completionHapticCounter: Int = 0

    private var defaultWeightUnit: WeightUnit {
        container.currentUser?.preferredWeightUnit ?? .lb
    }

    public init(sessionTemplate: FullSessionTemplate?, cycleRun: CycleRun?) {
        self.sessionTemplate = sessionTemplate
        self.cycleRun = cycleRun
        self.initialRestTimerSeconds = 0
    }

    internal init(
        sessionTemplate: FullSessionTemplate?,
        cycleRun: CycleRun?,
        initialRestTimerSeconds: Int = 0
    ) {
        self.sessionTemplate = sessionTemplate
        self.cycleRun = cycleRun
        self.initialRestTimerSeconds = initialRestTimerSeconds
    }

    public var body: some View {
        NavigationStack {
            Group {
                if let viewModel {
                    workoutContent(vm: viewModel)
                } else {
                    ProgressView("Preparing session…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.Colors.surfaceBase)
                }
            }
            .navigationTitle(viewModel?.session?.titleSnapshot ?? "Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        timerTask?.cancel()
                        TimerNotificationScheduler.cancel()
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onDisappear {
            timerTask?.cancel()
            TimerNotificationScheduler.cancel()
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: hapticCounter)
        .sensoryFeedback(.success, trigger: completionHapticCounter)
        .task {
            if viewModel == nil, let user = container.currentUser {
                let vm = ActiveWorkoutViewModel(
                    workoutRepository: container.workoutRepository,
                    exerciseRepository: container.exerciseRepository,
                    vbtRecordingRepository: container.vbtRecordingRepository
                )
                do {
                    try await vm.startSession(
                        from: sessionTemplate,
                        cycleRun: cycleRun,
                        ownerUserId: user.id,
                        defaultUnit: user.preferredWeightUnit
                    )
                    sessionStartDate = vm.session?.performedAt ?? Date()
                    viewModel = vm
                    if initialRestTimerSeconds > 0 {
                        startTimer(seconds: initialRestTimerSeconds)
                    }
                } catch {
                    if Task.isCancelled || error.isCancellation { return }
                    vm.errorMessage = error.localizedDescription
                    viewModel = vm
                }
            }
        }
    }

    // MARK: - Main Content, Top Stepper & Bottom Controls

    @ViewBuilder
    private func workoutContent(vm: ActiveWorkoutViewModel) -> some View {
        let blocks = vm.blockGroups
        let safeIndex = blocks.isEmpty ? 0 : min(currentBlockIndex, blocks.count - 1)

        ScrollView {
            VStack(spacing: Theme.Spacing.lg) {
                if let errorMessage = vm.errorMessage {
                    InlineBanner(
                        message: errorMessage,
                        systemImage: "exclamationmark.triangle.fill",
                        tone: .error
                    )
                }

                    if blocks.isEmpty {
                    ContentUnavailableView(
                        "No Exercises Yet",
                        systemImage: "dumbbell.fill",
                        description: Text("Add an exercise below to start logging sets.")
                    )
                    .padding(.vertical, Theme.Spacing.xl)
                    .frame(maxWidth: .infinity)
                    .glassCard()
                } else {
                    blockCard(block: blocks[safeIndex], vm: vm)
                        .id(blocks[safeIndex].id)
                }

                Button {
                    isShowingExercisePicker = true
                } label: {
                    Label {
                        Text("Add Exercise")
                            .foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(Theme.Colors.accent)
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .glassCard()
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .background {
            ZStack(alignment: .top) {
                Theme.Colors.surfaceBase.ignoresSafeArea()
                Theme.Colors.ambientGlow
                    .frame(height: 180)
                    .ignoresSafeArea(edges: .top)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                stickySessionHeader(vm: vm)
                if !blocks.isEmpty {
                    blockStepperBar(blocks: blocks, safeIndex: safeIndex)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Theme.Spacing.sm) {
                if timerTotalSeconds > 0 {
                    timerBar
                        .frame(maxWidth: Theme.Layout.readableMaxWidth)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                } else if let toast = completedTimerToast {
                    timerCompletionToastBar(toast: toast, vm: vm)
                        .frame(maxWidth: Theme.Layout.readableMaxWidth)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }

                blockNavigationBar(blocks: blocks, safeIndex: safeIndex, vm: vm)
            }
        }
        .sheet(isPresented: $isShowingExercisePicker) {
            NavigationStack {
                ExerciseLibraryView { exercise in
                    let unit = defaultWeightUnit
                    Task {
                        do {
                            try await vm.addExercise(exercise, defaultUnit: unit)
                            let targetIndex = max(0, vm.blockGroups.count - 1)
                            selectBlock(index: targetIndex)
                        } catch {
                            vm.errorMessage = "Could not add exercise: \(error.localizedDescription)"
                        }
                    }
                    isShowingExercisePicker = false
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { isShowingExercisePicker = false }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(item: $skipTarget) { group in
            SkipExerciseSheet(exerciseName: group.exercise.name) { reason in
                Task {
                    do {
                        try await vm.skipExercise(blockLabel: group.blockLabel, exerciseId: group.exercise.id, reason: reason)
                    } catch {
                        vm.errorMessage = "Could not skip exercise: \(error.localizedDescription)"
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: Binding(
            get: { vbtTarget != nil },
            set: { if !$0 { vbtTarget = nil } }
        )) {
            if let target = vbtTarget {
                container.vbtLauncher.makeCameraView(for: target.set, exercise: target.exercise) { recording in
                    vm.attachVBTRecording(recording)
                }
            }
        }
        .sheet(item: $replayReviewTarget) { reviewVM in
            PostSetVBTReviewView(viewModel: reviewVM)
        }
        .sheet(item: $historyTarget) { target in
            ExerciseHistorySheet(
                exercise: target.exercise,
                displayUnit: target.displayUnit
            )
            .environment(container)
        }
        .sheet(item: $completedSummary) { summary in
            SessionSummaryView(summary: summary) {
                completedSummary = nil
                dismiss()
            }
            .interactiveDismissDisabled()
        }
        .sheet(item: $keypadTarget) { target in
            NumericKeypadSheet(
                title: target.title,
                subtitle: target.subtitle,
                allowsDecimal: target.allowsDecimal,
                initialValue: target.initialValue,
                quickStep: target.quickStep,
                unitSuffix: target.unitSuffix
            ) { newValue in
                let defaultHeightUnit: LengthUnit = (target.weightUnit == .kg) ? .centimetres : .inches
                Task {
                    await vm.updateSet(id: target.setId) { set in
                        switch target.field {
                        case .weight:
                            set.weightValue = newValue
                            set.weightUnit = target.weightUnit
                        case .reps:
                            set.repsCompleted = newValue.map { Int($0.rounded()) }
                        case .rpe:
                            set.rpeActual = newValue
                        case .boxHeight:
                            set.heightValue = newValue
                            set.heightUnit = set.heightUnit ?? defaultHeightUnit
                        }
                    }
                }
            }
        }
    }

    private func selectBlock(index: Int) {
        if reduceMotion {
            currentBlockIndex = index
        } else {
            withAnimation(.snappy(duration: 0.25)) {
                currentBlockIndex = index
            }
        }
    }

    private func stickySessionHeader(vm: ActiveWorkoutViewModel) -> some View {
        let blocks = vm.blockGroups
        let totalBlocks = blocks.count
        let completedBlocks = blocks.filter { block in
            let sets = block.exercises.flatMap(\.sets)
            return !sets.isEmpty && sets.allSatisfy(\.isCompleted)
        }.count
        let totalSets = max(1, vm.loggedSets.count)
        let completedSets = vm.loggedSets.filter(\.isCompleted).count
        let progress = Double(completedSets) / Double(totalSets)

        return HStack(spacing: Theme.Spacing.sm + 2) {
            TimelineView(.periodic(from: sessionStartDate, by: 1.0)) { context in
                let elapsed = max(0, Int(context.date.timeIntervalSince(sessionStartDate)))
                HStack(spacing: Theme.Spacing.xs) {
                    Image(systemName: "clock")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(formatElapsed(elapsed))
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .fontDesign(.rounded)
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }

            HStack(spacing: Theme.Spacing.xs + 2) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(completedBlocks > 0 ? Theme.Colors.volt : Color.white.opacity(0.28))
                        .frame(width: 6, height: 6)
                    Text("\(completedBlocks)/\(totalBlocks) blk")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .fontDesign(.rounded)
                        .foregroundStyle(completedBlocks > 0 ? Theme.Colors.volt : .primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .contentTransition(.numericText())
                }

                Rectangle()
                    .fill(Theme.Colors.hairline)
                    .frame(width: 1, height: 12)

                Text("\(completedSets)/\(vm.loggedSets.count) sets")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .fontDesign(.rounded)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(.numericText())

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.12))
                        Capsule()
                            .fill(Theme.Colors.optimalGradient)
                            .frame(width: max(4, geo.size.width * progress))
                            .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: progress)
                    }
                }
                .frame(width: 24, height: 5)
            }
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, 6)
            .background(Theme.Colors.surfaceElevated, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
            )
            .layoutPriority(0)

            Spacer(minLength: Theme.Spacing.xs)

            Button {
                finishAndDismiss(vm: vm)
            } label: {
                Text("Finish")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, Theme.Spacing.lg)
                    .frame(minHeight: Theme.Layout.minTapTarget)
                    .background(Theme.Colors.accentGradient, in: Capsule())
            }
            .buttonStyle(.plain)
            .layoutPriority(1)
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.sm)
        .background(.ultraThinMaterial)
        .background(Theme.Colors.surfaceCard.opacity(0.75))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.Colors.hairline)
                .frame(height: 0.5)
        }
    }

    private func blockStepperBar(blocks: [ActiveBlockGroup], safeIndex: Int) -> some View {
        let currentBlock = blocks[safeIndex]

        return HStack(spacing: Theme.Spacing.md) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.xs + 2) {
                    ForEach(Array(blocks.enumerated()), id: \.element.id) { index, block in
                        let isSelected = index == safeIndex
                        let blockSets = block.exercises.flatMap(\.sets)
                        let allDone = !blockSets.isEmpty && blockSets.allSatisfy(\.isCompleted)

                        Button {
                            selectBlock(index: index)
                        } label: {
                            HStack(spacing: Theme.Spacing.xs) {
                                Circle()
                                    .fill(allDone ? Theme.Colors.optimal : (isSelected ? Theme.Colors.volt : Color.white.opacity(0.28)))
                                    .frame(width: 6, height: 6)

                                Text(block.label)
                                    .font(.subheadline.monospacedDigit().weight(isSelected ? .bold : .semibold))
                                    .fontDesign(.rounded)
                                    .foregroundStyle(isSelected ? Theme.Colors.volt : .secondary)
                            }
                            .padding(.horizontal, Theme.Spacing.md)
                            .frame(minHeight: 34)
                            .background(
                                isSelected ? Theme.Colors.voltTint : Theme.Colors.surfaceBase.opacity(0.6),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .stroke(isSelected ? Theme.Colors.volt.opacity(0.75) : Theme.Colors.hairline, lineWidth: isSelected ? 1 : 0.5)
                            )
                            .shadow(color: isSelected ? Theme.Colors.volt.opacity(0.18) : .clear, radius: 6, y: 0)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Block \(block.label)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }

            Text("Block \(currentBlock.label) · \(safeIndex + 1)/\(blocks.count)")
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .fontDesign(.rounded)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.sm)
        .background(Theme.Colors.surfaceCard.opacity(0.96))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.Colors.hairline)
                .frame(height: 0.5)
        }
    }

    private func blockNavigationBar(blocks: [ActiveBlockGroup], safeIndex: Int, vm: ActiveWorkoutViewModel) -> some View {
        let canGoPrevious = safeIndex > 0
        let hasNext = safeIndex < blocks.count - 1

        return HStack(spacing: Theme.Spacing.md) {
            Button {
                guard canGoPrevious else { return }
                selectBlock(index: safeIndex - 1)
            } label: {
                Label("Previous Block", systemImage: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(canGoPrevious ? .primary : .tertiary)
                    .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                    .background(Theme.Colors.surfaceElevated.opacity(canGoPrevious ? 1 : 0.45), in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                            .stroke(Theme.Colors.glassRim, lineWidth: canGoPrevious ? 0.75 : 0)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canGoPrevious)

            if hasNext {
                Button {
                    selectBlock(index: safeIndex + 1)
                } label: {
                    HStack(spacing: Theme.Spacing.xs + 2) {
                        Text("Next Block")
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                    .background(Theme.Colors.accentGradient, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    finishAndDismiss(vm: vm)
                } label: {
                    Label("Finish Workout", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                        .background(Theme.Colors.optimalGradient, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: Theme.Layout.readableMaxWidth)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.sm + 2)
        .background(Theme.Colors.surfaceCard)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Theme.Colors.hairline)
                .frame(height: 0.5)
        }
    }

    private func finishAndDismiss(vm: ActiveWorkoutViewModel) {
        Task {
            do {
                let finishedAt = Date()
                try await vm.finishWorkout(completedAt: finishedAt)
                timerTask?.cancel()
                TimerNotificationScheduler.cancel()
                completionHapticCounter += 1

                let unit = defaultWeightUnit
                let elapsed = max(0, Int(finishedAt.timeIntervalSince(sessionStartDate)))
                let completedSets = vm.loggedSets.filter(\.isCompleted)
                let volumeKg = RunComparisonEngine.sessionVolumeKg(sets: completedSets)
                let volumeDisplay = WeightMath.fromKilograms(volumeKg, to: unit)

                var exerciseItems: [ExerciseSummaryItem] = []
                for block in vm.blockGroups {
                    for group in block.exercises {
                        let done = group.sets.filter(\.isCompleted)
                        guard !done.isEmpty else { continue }
                        let bestVel = done.compactMap { vm.vbtRecordingsBySetId[$0.id]?.last?.meanVelocityMps }.max()
                        let highlight = exerciseHighlightText(sets: done, defaultUnit: unit)
                        exerciseItems.append(
                            ExerciseSummaryItem(
                                id: group.exercise.id,
                                name: group.exercise.name,
                                completedSets: done.count,
                                highlightText: highlight,
                                bestVelocityMps: bestVel
                            )
                        )
                    }
                }

                completedSummary = SessionSummaryData(
                    title: vm.session?.titleSnapshot ?? "Workout",
                    completedAt: finishedAt,
                    elapsedSeconds: elapsed,
                    completedSetCount: completedSets.count,
                    totalSetCount: vm.loggedSets.count,
                    totalVolumeDisplay: volumeDisplay,
                    weightUnit: unit,
                    exerciseSummaries: exerciseItems
                )
            } catch {
                vm.errorMessage = "Could not finish workout: \(error.localizedDescription)"
            }
        }
    }

    private func exerciseHighlightText(sets: [LoggedSet], defaultUnit: WeightUnit) -> String {
        if let topWeighted = sets.filter({ ($0.weightValue ?? 0) > 0 }).max(by: {
            WeightMath.toKilograms($0.weightValue ?? 0, unit: $0.weightUnit) < WeightMath.toKilograms($1.weightValue ?? 0, unit: $1.weightUnit)
        }),
           let weight = topWeighted.weightValue {
            let displayVal = topWeighted.weightUnit == defaultUnit
                ? weight
                : WeightMath.fromKilograms(WeightMath.toKilograms(weight, unit: topWeighted.weightUnit), to: defaultUnit)
            let formattedWeight = displayVal.formatted(.number.precision(.fractionLength(0...(topWeighted.weightUnit == defaultUnit ? 2 : 1))))
            if let reps = topWeighted.repsCompleted {
                return "Top: \(formattedWeight) \(defaultUnit.rawValue) × \(reps)"
            }
            return "Top: \(formattedWeight) \(defaultUnit.rawValue)"
        }
        if let maxDuration = sets.compactMap(\.durationSeconds).max() {
            return "Best: \(formatTimer(maxDuration))"
        }
        if let maxReps = sets.compactMap(\.repsCompleted).max() {
            return "Best: \(maxReps) reps"
        }
        return "\(sets.count) sets completed"
    }

    // MARK: - Block & Exercise Cards

    private func blockCard(block: ActiveBlockGroup, vm: ActiveWorkoutViewModel) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            HStack(spacing: Theme.Spacing.sm) {
                Label("Block \(block.label)", systemImage: "square.stack.3d.up.fill")
                    .font(Theme.Typography.sectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                if block.blockType != .straight {
                    Text(block.blockType.rawValue.capitalized)
                        .font(Theme.Typography.metadataPill)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Theme.Spacing.sm)
                        .padding(.vertical, 3)
                        .background(Theme.Colors.surfaceElevated, in: Capsule())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Spacer()
            }

            ForEach(Array(block.exercises.enumerated()), id: \.element.id) { idx, group in
                if idx > 0 {
                    Divider()
                        .overlay(Theme.Colors.hairline)
                }
                exerciseSection(group: group, vm: vm)
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    @ViewBuilder
    private func exerciseSection(group: ActiveExerciseGroup, vm: ActiveWorkoutViewModel) -> some View {
        let skippedReason = vm.skippedReason(blockLabel: group.blockLabel, exerciseId: group.exercise.id)
        let firstSet = group.sets.first
        let resolvedProfiles = group.sets.map { set in
            ExerciseRecordingProfile.resolve(
                exercise: group.exercise,
                set: set,
                prescription: group.setPrescriptions[set.setNumber]
            )
        }
        let supportsBoxHeight = ExerciseRecordingProfile.supportsBoxHeight(exercise: group.exercise, set: firstSet)
        let showHeight = supportsBoxHeight && (resolvedProfiles.contains(where: \.showsHeight) || heightEnabledSlots.contains(group.id))
        let showWeightOverride = weightOverrideSlots[group.id]
        let showRPEOverride = rpeOverrideSlots[group.id]
        let effectiveShowsWeight = showWeightOverride ?? resolvedProfiles.contains(where: \.showsWeight)
        let effectiveShowsRPE = showRPEOverride ?? resolvedProfiles.contains(where: \.showsRPE)
        let uniformProfile = ExerciseRecordingProfile(
            showsWeight: effectiveShowsWeight,
            showsReps: resolvedProfiles.contains(where: \.showsReps),
            showsDurationTimer: resolvedProfiles.contains(where: \.showsDurationTimer),
            showsDurationInput: resolvedProfiles.contains(where: \.showsDurationInput),
            showsRPE: effectiveShowsRPE,
            showsHeight: showHeight
        )
        let videoURL = resolvedVideoURL(prescription: group.prescription, exercise: group.exercise)

        let uniqueRoles = Set(group.sets.map(\.setRole))
        let sharedNonWorkingRole: SetRole? = (uniqueRoles.count == 1 && uniqueRoles.first != .working) ? uniqueRoles.first : nil
        let hasMixedRoles = uniqueRoles.count > 1
        let allEachSide = !group.sets.isEmpty && group.sets.allSatisfy { $0.repsScope == .each }
        let exerciseUnit = vm.displayUnit(for: group.id, defaultUnit: defaultWeightUnit)

        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            // Exercise Title, Sleek Video & Speed CTAs + Options Menu
            HStack(alignment: .center, spacing: Theme.Spacing.sm) {
                Text(group.exercise.name)
                    .font(Theme.Typography.cardTitle)
                    .tracking(-0.3)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let videoURL {
                    Link(destination: videoURL) {
                        Label("Video", systemImage: "play.rectangle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, Theme.Spacing.md)
                            .frame(height: 34)
                            .background(Theme.Colors.surfaceElevated, in: Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                            )
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(minHeight: Theme.Layout.minTapTarget)
                            .contentShape(Rectangle())
                    }
                }

                if group.isVBTPrimary, let activeSet = group.sets.first(where: { !$0.isCompleted }) ?? group.sets.first {
                    let isJump = group.exercise.vbtProfile == .jump
                    Button {
                        vbtTarget = (activeSet, group.exercise)
                    } label: {
                        Label(isJump ? "Jump" : "Speed", systemImage: isJump ? "figure.jumprope" : "video.badge.waveform")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, Theme.Spacing.md)
                            .frame(height: 34)
                            .background(Theme.Colors.accentGradient, in: Capsule())
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(minHeight: Theme.Layout.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Menu {
                    Button {
                        skipTarget = group
                    } label: {
                        Label("Skip Exercise with Reason…", systemImage: "forward.end")
                    }
                    Button {
                        let unit = exerciseUnit
                        Task {
                            do {
                                try await vm.addSet(blockLabel: group.blockLabel, exerciseId: group.exercise.id, defaultUnit: unit)
                            } catch {
                                vm.errorMessage = "Could not add set: \(error.localizedDescription)"
                            }
                        }
                    } label: {
                        Label("Add Set", systemImage: "plus")
                    }
                    Button {
                        weightOverrideSlots[group.id] = !effectiveShowsWeight
                    } label: {
                        Label(effectiveShowsWeight ? "Hide Weight Input" : "Log Weight", systemImage: "scalemass")
                    }
                    Button {
                        rpeOverrideSlots[group.id] = !effectiveShowsRPE
                    } label: {
                        Label(effectiveShowsRPE ? "Hide RPE Input" : "Log RPE", systemImage: "gauge.medium")
                    }
                    if supportsBoxHeight {
                        Button {
                            if heightEnabledSlots.contains(group.id) {
                                heightEnabledSlots.remove(group.id)
                            } else {
                                heightEnabledSlots.insert(group.id)
                            }
                        } label: {
                            Label(showHeight ? "Hide Box Height" : "Log Box Height", systemImage: "ruler")
                        }
                    }
                    if let activeSet = group.sets.first(where: { !$0.isCompleted }) ?? group.sets.first {
                        let isJump = group.exercise.vbtProfile == .jump
                        Button {
                            vbtTarget = (activeSet, group.exercise)
                        } label: {
                            Label(isJump ? "Track Jump (VBT)" : "Track Speed (VBT)", systemImage: isJump ? "figure.jumprope" : "video.badge.waveform")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                }
                .accessibilityLabel("Exercise options")
            }

            // Single-line horizontal metadata pills + per-exercise lb | kg toggle
            HStack(spacing: Theme.Spacing.sm) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.xs + 2) {
                        headerMetadataPill(group.exercise.equipmentType.displayName, systemImage: "dumbbell.fill")

                        if let tempo = group.prescription?.tempo, !tempo.isEmpty {
                            headerMetadataPill("Tempo \(tempo)", systemImage: "metronome.fill", monospaced: true)
                        }

                        if let sharedRole = sharedNonWorkingRole {
                            headerMetadataPill(roleDisplayName(sharedRole), systemImage: "flame.fill")
                        }

                        if allEachSide {
                            headerMetadataPill("Each side", systemImage: "arrow.left.and.right")
                        }

                        if group.sets.contains(where: \.isPerHand) {
                            headerMetadataPill("2-DB", systemImage: "dumbbell.fill")
                        }
                    }
                }

                if effectiveShowsWeight {
                    weightUnitToggle(for: group.id, currentUnit: exerciseUnit, vm: vm)
                }
            }

            // Dedicated Coach Cues Card
            if let cues = group.prescription?.cues, !cues.isEmpty {
                HStack(alignment: .top, spacing: Theme.Spacing.sm) {
                    Image(systemName: "text.quote")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.Colors.accent)
                        .padding(.top, 2)

                    Text(cues)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(Theme.Spacing.md)
                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
            }

            // Fill Set 1 Weight Pill
            if group.sets.count > 1 && effectiveShowsWeight && skippedReason == nil {
                let firstDisplayWeight = firstSet.flatMap { vm.displayWeight(for: $0, displayUnit: exerciseUnit) }
                let firstFormattedWeight = firstSet.flatMap { formattedDisplayWeight(for: $0, in: exerciseUnit, vm: vm) }
                let hasValidFirstWeight = (firstDisplayWeight ?? 0) > 0
                Button {
                    Task {
                        do {
                            try await vm.fillRemainingSetsWithFirstSetWeight(
                                blockLabel: group.blockLabel,
                                exerciseId: group.exercise.id
                            )
                        } catch {
                            vm.errorMessage = "Could not fill weight: \(error.localizedDescription)"
                        }
                    }
                } label: {
                    if let formatted = firstFormattedWeight, hasValidFirstWeight {
                        Label("Fill \(formatted) \(exerciseUnit.rawValue) to All", systemImage: "arrow.down.to.line")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .contentTransition(.numericText())
                    } else {
                        Label("Fill Set 1 Weight", systemImage: "arrow.down.to.line")
                            .font(.caption.weight(.semibold))
                    }
                }
                .foregroundStyle(hasValidFirstWeight ? Theme.Colors.accent : .secondary)
                .padding(.horizontal, Theme.Spacing.md)
                .frame(minHeight: 34)
                .background(Theme.Colors.surfaceElevated, in: Capsule())
                .buttonStyle(.plain)
                .disabled(!hasValidFirstWeight)
            }

            if let skippedReason {
                InlineBanner(
                    message: "Skipped — \(skippedReason)",
                    systemImage: "forward.end.circle.fill",
                    tone: .warning
                )
            } else {
                // Strong-style column header strip (strictly aligned with all rows)
                if !group.sets.isEmpty {
                    columnHeaderStrip(
                        showsWeight: uniformProfile.showsWeight,
                        weightUnit: exerciseUnit,
                        showsDurationTimer: uniformProfile.showsDurationTimer,
                        showsReps: uniformProfile.showsReps,
                        showsRPE: uniformProfile.showsRPE,
                        showsHeight: uniformProfile.showsHeight
                    )
                }

                VStack(spacing: 0) {
                    ForEach(Array(group.sets.enumerated()), id: \.element.id) { index, set in
                        setLoggerRow(
                            set: set,
                            exerciseName: group.exercise.name,
                            rx: group.setPrescriptions[set.setNumber],
                            profile: uniformProfile,
                            displayUnit: exerciseUnit,
                            showsMixedRoleBadge: hasMixedRoles,
                            vm: vm
                        )

                        if index < group.sets.count - 1 && !set.isCompleted {
                            Rectangle()
                                .fill(Theme.Colors.hairline)
                                .frame(height: 0.5)
                                .padding(.horizontal, Theme.Spacing.xs)
                        }
                    }
                }

                exerciseFooterActions(group: group, sampleProfile: uniformProfile, displayUnit: exerciseUnit, vm: vm)
            }
        }
    }

    @ViewBuilder
    private func exerciseFooterActions(
        group: ActiveExerciseGroup,
        sampleProfile: ExerciseRecordingProfile?,
        displayUnit: WeightUnit,
        vm: ActiveWorkoutViewModel
    ) -> some View {
        let isTimed = sampleProfile?.showsDurationTimer == true
        let restSeconds = group.prescription?.restSeconds
        let activeSet = group.sets.first(where: { !$0.isCompleted }) ?? group.sets.first
        let activeRx = activeSet.flatMap { group.setPrescriptions[$0.setNumber] }
        let holdSeconds = activeSet.map { targetDurationSeconds(for: $0, rx: activeRx) } ?? 30
        let latestPrevSummary = activeSet.flatMap { vm.previousReferenceText(for: $0, displayUnit: displayUnit) }

        VStack(spacing: Theme.Spacing.sm) {
            if isTimed || restSeconds != nil {
                HStack(spacing: Theme.Spacing.sm) {
                    if isTimed {
                        Button {
                            startTimer(seconds: holdSeconds, title: group.exercise.name)
                        } label: {
                            HStack(spacing: Theme.Spacing.sm) {
                                Image(systemName: "play.circle.fill")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.Colors.accent)
                                Text("Start Timer · \(formatTimer(holdSeconds))")
                                    .font(.body.monospacedDigit().weight(.semibold))
                                    .fontDesign(.rounded)
                                    .foregroundStyle(.primary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                            .overlay(
                                RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                                    .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if let restSeconds {
                        Button {
                            startTimer(seconds: restSeconds, title: "Rest")
                        } label: {
                            HStack(spacing: Theme.Spacing.sm) {
                                Image(systemName: "timer")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.Colors.accent)
                                Text("Rest · \(formatTimer(restSeconds))")
                                    .font(.body.monospacedDigit().weight(.semibold))
                                    .fontDesign(.rounded)
                                    .foregroundStyle(.primary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                            .overlay(
                                RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                                    .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button {
                historyTarget = ExerciseHistoryTarget(exercise: group.exercise, displayUnit: displayUnit)
            } label: {
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Text("Previous History")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)

                    Spacer(minLength: Theme.Spacing.sm)

                    Text(latestPrevSummary ?? "View past logs")
                        .font(.subheadline.monospacedDigit())
                        .fontDesign(.rounded)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, Theme.Spacing.md)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                        .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.top, Theme.Spacing.xs)
    }

    private func headerMetadataPill(_ text: String, systemImage: String? = nil, monospaced: Bool = false) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(text)
                .font(monospaced ? Theme.Typography.metadataPill.monospacedDigit() : Theme.Typography.metadataPill)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, Theme.Spacing.sm + 2)
        .padding(.vertical, 5)
        .background(Theme.Colors.surfaceElevated, in: Capsule())
        .overlay(
            Capsule()
                .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
        )
    }

    private func columnHeaderStrip(
        showsWeight: Bool,
        weightUnit: WeightUnit,
        showsDurationTimer: Bool,
        showsReps: Bool,
        showsRPE: Bool,
        showsHeight: Bool
    ) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            Text("SET")
                .frame(width: 44, alignment: .center)

            if showsWeight {
                Text("WEIGHT (\(weightUnit.rawValue.uppercased()))")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            if showsDurationTimer {
                Label("TIME", systemImage: "timer")
                    .labelStyle(.titleOnly)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            if showsReps {
                Label("REPS", systemImage: "repeat")
                    .labelStyle(.titleOnly)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            if showsRPE {
                Label("RPE", systemImage: "gauge.medium")
                    .labelStyle(.titleOnly)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            if showsHeight {
                Label("BOX", systemImage: "ruler")
                    .labelStyle(.titleOnly)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            Image(systemName: "checkmark")
                .frame(width: Theme.Layout.minTapTarget, alignment: .center)
        }
        .font(.caption.weight(.bold))
        .tracking(0.6)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Theme.Spacing.xs)
    }

    // MARK: - High-Contrast Set Row (Strong Ergonomics)

    @ViewBuilder
    private func setLoggerRow(
        set: LoggedSet,
        exerciseName: String,
        rx: SetPrescription?,
        profile: ExerciseRecordingProfile,
        displayUnit: WeightUnit,
        showsMixedRoleBadge: Bool,
        vm: ActiveWorkoutViewModel
    ) -> some View {
        let wellBackground = Theme.Colors.surfaceElevated
        let effectiveDuration = targetDurationSeconds(for: set, rx: rx)

        VStack(alignment: .leading, spacing: Theme.Spacing.xs + 2) {
            HStack(spacing: Theme.Spacing.sm) {
                // SET number (+ tiny single-letter badge only when roles differ across sets)
                HStack(spacing: 3) {
                    Text("\(set.setNumber)")
                        .font(Theme.Typography.numericInput)
                        .fontDesign(.rounded)
                        .foregroundStyle(set.isCompleted ? Theme.Colors.optimal : .primary)

                    if showsMixedRoleBadge && set.setRole != .working {
                        Text(shortRoleCode(set.setRole))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 44, alignment: .center)

                // WEIGHT keypad button well
                if profile.showsWeight {
                    let placeholder = displayUnit.rawValue
                    let display = formattedDisplayWeight(for: set, in: displayUnit, vm: vm)
                    let keypadInitial = vm.displayWeight(for: set, displayUnit: displayUnit).map { val in
                        set.weightUnit == displayUnit ? val : (val * 10).rounded() / 10
                    }

                    Button {
                        keypadTarget = KeypadTarget(
                            setId: set.id,
                            field: .weight,
                            title: "Weight",
                            subtitle: "\(exerciseName) · Set \(set.setNumber)",
                            allowsDecimal: true,
                            initialValue: keypadInitial,
                            quickStep: displayUnit == .kg ? 2.5 : 5,
                            unitSuffix: displayUnit.rawValue,
                            weightUnit: displayUnit
                        )
                    } label: {
                        Text(display ?? placeholder)
                            .font(Theme.Typography.numericInput)
                            .fontDesign(.rounded)
                            .foregroundStyle(display == nil ? .tertiary : .primary)
                            .contentTransition(.numericText())
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(wellBackground, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Set \(set.setNumber) weight")
                }

                // DURATION control (pre-filled with higher range target, formatted 0:20 / 0:30 / 5:00)
                if profile.showsDurationTimer {
                    HStack(spacing: 0) {
                        Button {
                            let next = max(5, effectiveDuration - 5)
                            Task { await vm.updateSet(id: set.id) { $0.durationSeconds = next } }
                        } label: {
                            Image(systemName: "minus")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.secondary)
                                .frame(width: Theme.Layout.minTapTarget, height: 46)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Decrease duration by 5 seconds")

                        Spacer(minLength: 4)

                        Text(formatTimer(effectiveDuration))
                            .font(Theme.Typography.timerReadout)
                            .fontDesign(.rounded)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)
                            .contentTransition(.numericText())

                        Spacer(minLength: 4)

                        Button {
                            let next = effectiveDuration + 5
                            Task { await vm.updateSet(id: set.id) { $0.durationSeconds = next } }
                        } label: {
                            Image(systemName: "plus")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.secondary)
                                .frame(width: Theme.Layout.minTapTarget, height: 46)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Increase duration by 5 seconds")
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(wellBackground, in: RoundedRectangle(cornerRadius: 10))
                }

                // REPS keypad button well
                if profile.showsReps {
                    let placeholder = rx?.targetReps.map { "\($0)" } ?? "—"
                    let display = set.repsCompleted.map { "\($0)" }

                    Button {
                        keypadTarget = KeypadTarget(
                            setId: set.id,
                            field: .reps,
                            title: "Reps",
                            subtitle: "\(exerciseName) · Set \(set.setNumber)",
                            allowsDecimal: false,
                            initialValue: set.repsCompleted.map(Double.init) ?? rx?.targetReps.map(Double.init),
                            quickStep: 1,
                            unitSuffix: "reps",
                            weightUnit: displayUnit
                        )
                    } label: {
                        Text(display ?? placeholder)
                            .font(Theme.Typography.numericInput)
                            .fontDesign(.rounded)
                            .foregroundStyle(display == nil ? .tertiary : .primary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(wellBackground, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Set \(set.setNumber) reps")
                }

                // RPE keypad button well
                if profile.showsRPE {
                    let placeholder = rx?.targetRpe.map { String(format: "%.0f", $0) } ?? "—"
                    let display = set.rpeActual.map { $0.formatted(.number.precision(.fractionLength(0...1))) }

                    Button {
                        keypadTarget = KeypadTarget(
                            setId: set.id,
                            field: .rpe,
                            title: "RPE",
                            subtitle: "\(exerciseName) · Set \(set.setNumber)",
                            allowsDecimal: true,
                            initialValue: set.rpeActual ?? rx?.targetRpe,
                            quickStep: 0.5,
                            unitSuffix: "RPE",
                            weightUnit: displayUnit
                        )
                    } label: {
                        Text(display ?? placeholder)
                            .font(Theme.Typography.numericInput)
                            .fontDesign(.rounded)
                            .foregroundStyle(display == nil ? .tertiary : .primary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(wellBackground, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Set \(set.setNumber) RPE")
                }

                // BOX height keypad button well
                if profile.showsHeight {
                    let defaultHeightUnit: LengthUnit = (displayUnit == .kg) ? .centimetres : .inches
                    let activeUnit = set.heightUnit ?? defaultHeightUnit
                    let display = set.heightValue.map { $0.formatted(.number.precision(.fractionLength(0...1))) }

                    Button {
                        keypadTarget = KeypadTarget(
                            setId: set.id,
                            field: .boxHeight,
                            title: "Box Height",
                            subtitle: "\(exerciseName) · Set \(set.setNumber)",
                            allowsDecimal: true,
                            initialValue: set.heightValue,
                            quickStep: 2,
                            unitSuffix: activeUnit.rawValue,
                            weightUnit: displayUnit
                        )
                    } label: {
                        Text(display ?? activeUnit.rawValue)
                            .font(Theme.Typography.numericInput)
                            .fontDesign(.rounded)
                            .foregroundStyle(display == nil ? .tertiary : .primary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(wellBackground, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Set \(set.setNumber) box height")
                }

                // Tactile 32pt rounded-square checkbox inside 44x44pt hit target
                Button {
                    let willComplete = !set.isCompleted
                    if willComplete {
                        completionHapticCounter += 1
                    } else {
                        hapticCounter += 1
                    }
                    Task {
                        do {
                            if willComplete && profile.showsDurationTimer && set.durationSeconds == nil {
                                await vm.updateSet(id: set.id) { $0.durationSeconds = effectiveDuration }
                            }
                            try await vm.toggleSetCompleted(setId: set.id)
                        } catch {
                            vm.errorMessage = "Could not complete set: \(error.localizedDescription)"
                        }
                    }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9)
                            .fill(
                                set.isCompleted
                                    ? AnyShapeStyle(Theme.Colors.optimalGradient)
                                    : AnyShapeStyle(Theme.Colors.surfaceElevated)
                            )
                            .frame(width: 32, height: 32)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(
                                        set.isCompleted ? Theme.Colors.optimal : Color.white.opacity(0.22),
                                        lineWidth: 1.5
                                    )
                            )

                        Image(systemName: "checkmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(set.isCompleted ? .black : Color.white.opacity(0.32))
                    }
                    .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(set.isCompleted ? "Mark set \(set.setNumber) incomplete" : "Complete set \(set.setNumber)")
            }

            // Per-set-only secondary badges (% Top Set, AMRAP, VBT velocity)
            if hasPerSetBadges(set: set, rx: rx, vm: vm) {
                HStack(spacing: Theme.Spacing.xs + 2) {
                    if let pct = rx?.loadPercentage, rx?.loadPrescriptionType == .percentTopSet {
                        Text("\(Int(pct))% Top Set")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Theme.Colors.accent)
                    }
                    if rx?.isAmrap == true {
                        Text("AMRAP")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.Colors.moderate)
                    }
                    if let recording = vm.vbtRecordingsBySetId[set.id]?.last {
                        let canReplay = recording.videoLocalPath != nil || recording.rawTrajectoryPath != nil
                        Spacer()
                        if canReplay {
                            Button {
                                Task {
                                    if let fetched = try? await container.vbtRecordingRepository.fetchRecordings(for: set.id),
                                       let latest = fetched.last {
                                        replayReviewTarget = PostSetVBTReviewViewModel(
                                            recording: latest.recording,
                                            reps: latest.reps,
                                            vbtRecordingRepository: container.vbtRecordingRepository,
                                            clipStorageManager: container.clipStorageManager
                                        )
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "play.circle.fill")
                                        .font(.caption.weight(.semibold))
                                    if let mean = recording.meanVelocityMps {
                                        Text(String(format: "%.2f m/s", mean))
                                            .font(.caption.monospacedDigit().weight(.bold))
                                    } else {
                                        Text("Replay")
                                            .font(.caption.weight(.semibold))
                                    }
                                }
                                .foregroundStyle(Theme.Colors.optimal)
                                .padding(.horizontal, Theme.Spacing.sm)
                                .padding(.vertical, 4)
                                .background(Theme.Colors.optimalTint, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Replay set \(set.setNumber) video")
                        } else if let mean = recording.meanVelocityMps {
                            Text(String(format: "%.2f m/s", mean))
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(Theme.Colors.optimal)
                        }
                    }
                }
                .padding(.leading, 42)
            }
        }
        .padding(.horizontal, Theme.Spacing.xs)
        .padding(.vertical, Theme.Spacing.sm + 2)
        .background(
            set.isCompleted ? Theme.Colors.optimalTint : Color.clear,
            in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
        )
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: set.isCompleted)
    }

    private func hasPerSetBadges(set: LoggedSet, rx: SetPrescription?, vm: ActiveWorkoutViewModel) -> Bool {
        if (rx?.loadPercentage != nil && rx?.loadPrescriptionType == .percentTopSet) || rx?.isAmrap == true {
            return true
        }
        guard let latest = vm.vbtRecordingsBySetId[set.id]?.last else { return false }
        return latest.meanVelocityMps != nil || latest.videoLocalPath != nil || latest.rawTrajectoryPath != nil
    }

    // MARK: - Floating Rest Timer Capsule

    private var timerBar: some View {
        let progress = timerTotalSeconds > 0
            ? Double(timerRemainingSeconds) / Double(timerTotalSeconds)
            : 0.0

        return VStack(spacing: 0) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.white.opacity(0.12))
                    Rectangle()
                        .fill(Theme.Colors.accentGradient)
                        .frame(width: max(0, geo.size.width * progress))
                        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: progress)
                }
            }
            .frame(height: 4)

            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "timer")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.Colors.accent)

                Text(formatTimer(timerRemainingSeconds))
                    .font(.title.monospacedDigit().weight(.bold))
                    .fontDesign(.rounded)
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())

                Spacer()

                Button("-15s") {
                    adjustTimer(by: -15)
                }
                .font(.body.monospacedDigit().weight(.semibold))
                .foregroundStyle(.primary)
                .frame(minWidth: Theme.Layout.minTapTarget, minHeight: Theme.Layout.minTapTarget)
                .padding(.horizontal, Theme.Spacing.xs)
                .background(Theme.Colors.surfaceElevated, in: Capsule())
                .buttonStyle(.plain)

                Button("+15s") {
                    adjustTimer(by: 15)
                }
                .font(.body.monospacedDigit().weight(.semibold))
                .foregroundStyle(.primary)
                .frame(minWidth: Theme.Layout.minTapTarget, minHeight: Theme.Layout.minTapTarget)
                .padding(.horizontal, Theme.Spacing.xs)
                .background(Theme.Colors.surfaceElevated, in: Capsule())
                .buttonStyle(.plain)

                Button("Skip") {
                    timerTask?.cancel()
                    TimerNotificationScheduler.cancel()
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                        timerTotalSeconds = 0
                        timerRemainingSeconds = 0
                    }
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .padding(.horizontal, Theme.Spacing.md)
                .frame(minHeight: Theme.Layout.minTapTarget)
                .background(Theme.Colors.surfaceElevated, in: Capsule())
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.vertical, Theme.Spacing.md)
        }
        .background(Theme.Colors.surfaceCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        )
        .padding(.horizontal, Theme.Spacing.lg)
    }

    private func timerCompletionToastBar(toast: TimerCompletionToast, vm: ActiveWorkoutViewModel) -> some View {
        let message = toast.title == "Rest" ? "Rest complete" : "Time's up · \(toast.title)"

        return HStack(spacing: Theme.Spacing.md) {
            Image(systemName: "bell.badge.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.Colors.volt)

            Text(message)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer()

            Button("Restart") {
                startTimer(seconds: toast.seconds, title: toast.title)
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.black)
            .padding(.horizontal, Theme.Spacing.md)
            .frame(minHeight: Theme.Layout.minTapTarget)
            .background(Theme.Colors.voltGradient, in: Capsule())
            .contentShape(Capsule())
            .buttonStyle(.plain)

            Button {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                    completedTimerToast = nil
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: Theme.Layout.minTapTarget - 4, height: Theme.Layout.minTapTarget - 4)
                    .background(Theme.Colors.surfaceElevated, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss timer notification")
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.md)
        .glassCard()
        .padding(.horizontal, Theme.Spacing.lg)
    }

    // MARK: - Per-Exercise Weight Unit Toggle & Zero-Drift Conversion

    private func weightUnitToggle(for slot: ExerciseSlotKey, currentUnit: WeightUnit, vm: ActiveWorkoutViewModel) -> some View {
        HStack(spacing: 2) {
            ForEach([WeightUnit.lb, WeightUnit.kg], id: \.self) { unit in
                let isSelected = currentUnit == unit
                Button {
                    guard currentUnit != unit else { return }
                    hapticCounter += 1
                    if reduceMotion {
                        vm.setDisplayUnit(unit, for: slot)
                    } else {
                        withAnimation(.snappy(duration: 0.2)) {
                            vm.setDisplayUnit(unit, for: slot)
                        }
                    }
                } label: {
                    Text(unit.rawValue)
                        .font(.caption.monospacedDigit().weight(isSelected ? .bold : .semibold))
                        .fontDesign(.rounded)
                        .foregroundStyle(isSelected ? .white : .secondary)
                        .padding(.horizontal, Theme.Spacing.sm + 2)
                        .frame(height: 28)
                        .background(
                            isSelected ? AnyShapeStyle(Theme.Colors.accentGradient) : AnyShapeStyle(Color.clear),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Weight unit \(unit.rawValue)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.Colors.surfaceElevated, in: Capsule())
        .overlay(
            Capsule()
                .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
        )
        .frame(minHeight: Theme.Layout.minTapTarget)
        .contentShape(Rectangle())
    }

    private func formattedDisplayWeight(for set: LoggedSet, in displayUnit: WeightUnit, vm: ActiveWorkoutViewModel) -> String? {
        guard let value = vm.displayWeight(for: set, displayUnit: displayUnit) else { return nil }
        let maxDecimals = (set.weightUnit == displayUnit) ? 2 : 1
        return value.formatted(.number.precision(.fractionLength(0...maxDecimals)))
    }

    // MARK: - Timer Helpers

    private func startTimer(seconds: Int, title: String = "Rest") {
        timerTask?.cancel()
        let runId = UUID()
        activeTimerRunId = runId
        let safeSeconds = max(1, seconds)
        let capturedTitle = title
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
            completedTimerToast = nil
            activeTimerTitle = capturedTitle
            timerTotalSeconds = safeSeconds
            timerRemainingSeconds = safeSeconds
        }
        TimerNotificationScheduler.schedule(
            seconds: safeSeconds,
            title: capturedTitle == "Rest" ? "Rest Complete" : "\(capturedTitle) Complete",
            body: "Ready for your next set."
        )
        timerTask = Task { @MainActor in
            while timerRemainingSeconds > 0 && !Task.isCancelled && activeTimerRunId == runId {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, activeTimerRunId == runId else { return }
                timerRemainingSeconds = max(0, timerRemainingSeconds - 1)
                if timerRemainingSeconds == 0 {
                    completionHapticCounter += 1
                    TimerNotificationScheduler.cancel()
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                        timerTotalSeconds = 0
                        completedTimerToast = TimerCompletionToast(title: capturedTitle, seconds: safeSeconds)
                    }
                }
            }
        }
    }

    private func adjustTimer(by delta: Int) {
        let updated = max(0, timerRemainingSeconds + delta)
        if updated == 0 {
            timerTask?.cancel()
            TimerNotificationScheduler.cancel()
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                timerTotalSeconds = 0
                timerRemainingSeconds = 0
            }
        } else {
            timerTotalSeconds = max(timerTotalSeconds, updated)
            timerRemainingSeconds = updated
            TimerNotificationScheduler.schedule(
                seconds: updated,
                title: activeTimerTitle == "Rest" ? "Rest Complete" : "\(activeTimerTitle) Complete",
                body: "Ready for your next set."
            )
        }
    }

    private func resolvedVideoURL(prescription: ExercisePrescription?, exercise: Exercise) -> URL? {
        let raw = (prescription?.videoURL ?? exercise.videoURL)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw, !raw.isEmpty else { return nil }
        if raw.contains("://") {
            return URL(string: raw)
        }
        return URL(string: "https://\(raw)")
    }

    private func targetDurationSeconds(for set: LoggedSet, rx: SetPrescription?) -> Int {
        if let explicit = set.durationSeconds, explicit > 0 {
            return explicit
        }
        let maxRx = max(rx?.targetDurationMaxSec ?? 0, rx?.targetDurationMinSec ?? 0)
        return maxRx > 0 ? maxRx : 30
    }

    private func formatTimer(_ totalSeconds: Int) -> String {
        let mins = totalSeconds / 60
        let secs = totalSeconds % 60
        return String(format: "%d:%02d", mins, secs)
    }

    private func formatElapsed(_ totalSeconds: Int) -> String {
        let hrs = totalSeconds / 3600
        let mins = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }

    private func roleDisplayName(_ role: SetRole) -> String {
        switch role {
        case .warmup: "Warm-up"
        case .build: "Build"
        case .topSetRM: "Top RM"
        case .backoff: "Back-off"
        case .hard: "Hard"
        case .barOnly: "Bar Only"
        case .bwOnly: "BW Only"
        case .working: "Work"
        }
    }

    private func shortRoleCode(_ role: SetRole) -> String {
        switch role {
        case .warmup: "W"
        case .build: "B"
        case .topSetRM: "T"
        case .backoff: "BO"
        case .hard: "H"
        case .barOnly: "Bar"
        case .bwOnly: "BW"
        case .working: ""
        }
    }
}

private struct SkipExerciseSheet: View {
    @Environment(\.dismiss) private var dismiss
    let exerciseName: String
    let onSkip: (String) -> Void

    @State private var reason: String = ""
    private let presets = ["Knee pain", "Shoulder pain", "Back tightness", "Equipment busy", "Fatigue"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Quick Reasons") {
                    ForEach(presets, id: \.self) { preset in
                        Button(preset) {
                            onSkip(preset)
                            dismiss()
                        }
                    }
                }
                Section("Custom Reason") {
                    TextField("e.g. Slight wrist discomfort", text: $reason)
                    Button("Skip Exercise") {
                        onSkip(reason)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("Skip \(exerciseName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct ExerciseHistorySheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let exercise: Exercise
    let displayUnit: WeightUnit
    private let previewHistory: [ExerciseSessionHistory]?

    @State private var history: [ExerciseSessionHistory] = []
    @State private var isLoading: Bool = true
    @State private var showEmptySessions: Bool = false
    @State private var errorMessage: String?

    init(
        exercise: Exercise,
        displayUnit: WeightUnit,
        previewHistory: [ExerciseSessionHistory]? = nil
    ) {
        self.exercise = exercise
        self.displayUnit = displayUnit
        self.previewHistory = previewHistory
        if let previewHistory {
            self._history = State(initialValue: previewHistory)
            self._isLoading = State(initialValue: false)
        }
    }

    private var sortedHistory: [ExerciseSessionHistory] {
        history.sorted { $0.session.performedAt > $1.session.performedAt }
    }

    private var loggedSessions: [ExerciseSessionHistory] {
        sortedHistory.filter { $0.sets.contains(where: \.isCompleted) }
    }

    private var emptySessionCount: Int {
        max(0, sortedHistory.count - loggedSessions.count)
    }

    private var displayedSessions: [ExerciseSessionHistory] {
        showEmptySessions ? sortedHistory : loggedSessions
    }

    private var bestLoadDisplay: String {
        var bestKg = 0.0
        for entry in loggedSessions {
            for set in entry.sets where set.isCompleted {
                guard let w = set.weightValue, w > 0 else { continue }
                let kg = WeightMath.toKilograms(w, unit: set.weightUnit)
                bestKg = max(bestKg, kg)
            }
        }
        guard bestKg > 0 else { return "—" }
        let val = WeightMath.fromKilograms(bestKg, to: displayUnit)
        return "\(val.formatted(.number.precision(.fractionLength(0...1)))) \(displayUnit.rawValue)"
    }

    private var bestSecondaryMetric: (title: String, value: String) {
        var bestSeconds = 0
        var bestReps = 0
        for entry in loggedSessions {
            for set in entry.sets where set.isCompleted {
                if let secs = set.durationSeconds, secs > bestSeconds {
                    bestSeconds = secs
                }
                if let reps = set.repsCompleted, reps > bestReps {
                    bestReps = reps
                }
            }
        }
        if bestSeconds > 0 {
            let mins = bestSeconds / 60
            let rem = bestSeconds % 60
            return ("Best Time", String(format: "%d:%02d", mins, rem))
        }
        return ("Best Reps", bestReps > 0 ? "\(bestReps)" : "—")
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading history…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage {
                    InlineBanner(
                        message: errorMessage,
                        systemImage: "exclamationmark.triangle.fill",
                        tone: .error,
                        retryTitle: "Retry"
                    ) {
                        Task { await loadHistory() }
                    }
                    .padding(Theme.Spacing.lg)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                } else if loggedSessions.isEmpty && !showEmptySessions {
                    VStack(spacing: Theme.Spacing.lg) {
                        ContentUnavailableView(
                            "No Previous Logs",
                            systemImage: "clock.arrow.circlepath",
                            description: Text("Complete a set for \(exercise.name) to see past weights, reps, and times here.")
                        )
                        if emptySessionCount > 0 {
                            emptyToggleButton
                        }
                    }
                    .padding(Theme.Spacing.lg)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                            summaryStrip

                            ForEach(displayedSessions, id: \.session.id) { entry in
                                let olderEntry = immediatelyOlderLoggedSession(before: entry)
                                historySessionCard(entry, previousEntry: olderEntry)
                            }

                            if emptySessionCount > 0 {
                                emptyToggleButton
                            }
                        }
                        .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .padding(Theme.Spacing.lg)
                    }
                }
            }
            .editorialAmbientBackground(accent: Theme.TabAccent.today)
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.TabAccent.today.primary)
                }
            }
            .task {
                guard previewHistory == nil else { return }
                await loadHistory()
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }

    private var summaryStrip: some View {
        let secondary = bestSecondaryMetric
        return HStack(spacing: Theme.Spacing.sm) {
            summaryTile(title: "Best Load", value: bestLoadDisplay, systemImage: "scalemass.fill", tint: Theme.Colors.volt)
            summaryTile(title: secondary.title, value: secondary.value, systemImage: secondary.title == "Best Time" ? "stopwatch.fill" : "repeat", tint: Theme.Colors.accent)
            summaryTile(title: "Sessions", value: "\(loggedSessions.count)", systemImage: "calendar", tint: Theme.Colors.optimal)
        }
    }

    private func summaryTile(title: String, value: String, systemImage: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Label(title, systemImage: systemImage)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(value)
                .font(.headline.monospacedDigit().weight(.bold))
                .fontDesign(.rounded)
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.md)
        .glassCard()
    }

    private var emptyToggleButton: some View {
        Button {
            if reduceMotion {
                showEmptySessions.toggle()
            } else {
                withAnimation(.snappy(duration: 0.25)) {
                    showEmptySessions.toggle()
                }
            }
        } label: {
            Label(
                showEmptySessions
                    ? "Hide \(emptySessionCount) empty \(emptySessionCount == 1 ? "session" : "sessions")"
                    : "Show \(emptySessionCount) empty \(emptySessionCount == 1 ? "session" : "sessions")",
                systemImage: showEmptySessions ? "eye.slash" : "eye"
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
            .background(Theme.Colors.surfaceElevated, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func historySessionCard(_ entry: ExerciseSessionHistory, previousEntry: ExerciseSessionHistory?) -> some View {
        let completedSets = entry.sets.filter(\.isCompleted).sorted { $0.setNumber < $1.setNumber }
        let runLabel = entry.runNumber.map { "Cycle #\($0)" } ?? "Freestyle"
        let delta = previousEntry.flatMap { computeDeltaBadge(current: entry, previous: $0) }

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(alignment: .top, spacing: Theme.Spacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.session.titleSnapshot)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(entry.session.performedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: Theme.Spacing.xs) {
                    if let delta {
                        Text(delta.text)
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundStyle(delta.tint)
                            .padding(.horizontal, Theme.Spacing.sm)
                            .padding(.vertical, 4)
                            .background(delta.tint.opacity(0.16), in: Capsule())
                    }

                    Text(runLabel)
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Theme.Colors.accent)
                        .padding(.horizontal, Theme.Spacing.sm)
                        .padding(.vertical, 4)
                        .background(Theme.Colors.accentTint, in: Capsule())
                }
            }

            if completedSets.isEmpty {
                Text("No completed sets recorded.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(completedSets.enumerated()), id: \.element.id) { index, set in
                        HStack(spacing: Theme.Spacing.md) {
                            Text("Set \(set.setNumber)")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 56, alignment: .leading)

                            Text(formattedSetPerformance(set))
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .fontDesign(.rounded)
                                .foregroundStyle(.primary)

                            Spacer()

                            if set.isPerHand {
                                Text("2-DB")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, Theme.Spacing.sm)
                                    .padding(.vertical, 3)
                                    .background(Theme.Colors.surfaceElevated, in: Capsule())
                            }

                            if let rpe = set.rpeActual {
                                Text("RPE \(rpe.formatted(.number.precision(.fractionLength(0...1))))")
                                    .font(.caption.monospacedDigit().weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, Theme.Spacing.sm)
                                    .padding(.vertical, 3)
                                    .background(Theme.Colors.surfaceElevated, in: Capsule())
                            }
                        }
                        .padding(.vertical, Theme.Spacing.sm)

                        if index < completedSets.count - 1 {
                            Rectangle()
                                .fill(Theme.Colors.hairline)
                                .frame(height: 0.5)
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.md)
                .background(Theme.Colors.surfaceElevated.opacity(0.65), in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    private func immediatelyOlderLoggedSession(before entry: ExerciseSessionHistory) -> ExerciseSessionHistory? {
        guard let idx = loggedSessions.firstIndex(where: { $0.session.id == entry.session.id }) else { return nil }
        let nextIdx = idx + 1
        return loggedSessions.indices.contains(nextIdx) ? loggedSessions[nextIdx] : nil
    }

    private func computeDeltaBadge(
        current: ExerciseSessionHistory,
        previous: ExerciseSessionHistory
    ) -> (text: String, tint: Color)? {
        let curCompleted = current.sets.filter(\.isCompleted)
        let prevCompleted = previous.sets.filter(\.isCompleted)
        guard !curCompleted.isEmpty, !prevCompleted.isEmpty else { return nil }

        let curBestKg = curCompleted.compactMap { s -> Double? in
            guard let w = s.weightValue, w > 0 else { return nil }
            return WeightMath.toKilograms(w, unit: s.weightUnit)
        }.max()
        let prevBestKg = prevCompleted.compactMap { s -> Double? in
            guard let w = s.weightValue, w > 0 else { return nil }
            return WeightMath.toKilograms(w, unit: s.weightUnit)
        }.max()

        if let curKg = curBestKg, let prevKg = prevBestKg {
            let curVal = WeightMath.fromKilograms(curKg, to: displayUnit)
            let prevVal = WeightMath.fromKilograms(prevKg, to: displayUnit)
            let diff = curVal - prevVal
            let formatted = abs(diff).formatted(.number.precision(.fractionLength(0...1)))
            if abs(diff) < 0.05 {
                return ("0 \(displayUnit.rawValue)", .secondary)
            } else if diff > 0 {
                return ("+\(formatted) \(displayUnit.rawValue)", Theme.Colors.optimal)
            } else {
                return ("-\(formatted) \(displayUnit.rawValue)", Theme.Colors.strain)
            }
        }

        if let curSec = curCompleted.compactMap(\.durationSeconds).max(),
           let prevSec = prevCompleted.compactMap(\.durationSeconds).max() {
            let diff = curSec - prevSec
            let absDiff = abs(diff)
            let timeStr = String(format: "%d:%02d", absDiff / 60, absDiff % 60)
            if diff == 0 {
                return ("0:00", .secondary)
            } else if diff > 0 {
                return ("+\(timeStr)", Theme.Colors.optimal)
            } else {
                return ("-\(timeStr)", Theme.Colors.strain)
            }
        }

        if let curReps = curCompleted.compactMap(\.repsCompleted).max(),
           let prevReps = prevCompleted.compactMap(\.repsCompleted).max() {
            let diff = curReps - prevReps
            if diff == 0 {
                return ("0 reps", .secondary)
            } else if diff > 0 {
                return ("+\(diff) reps", Theme.Colors.optimal)
            } else {
                return ("\(diff) reps", Theme.Colors.strain)
            }
        }

        return nil
    }

    private func formattedSetPerformance(_ set: LoggedSet) -> String {
        var parts: [String] = []
        if let h = set.heightValue, let hu = set.heightUnit {
            parts.append("\(h.formatted(.number.precision(.fractionLength(0...1)))) \(hu.rawValue)")
        }
        if let w = set.weightValue, w > 0 {
            let kg = WeightMath.toKilograms(w, unit: set.weightUnit)
            let converted = WeightMath.fromKilograms(kg, to: displayUnit)
            parts.append("\(converted.formatted(.number.precision(.fractionLength(0...1)))) \(displayUnit.rawValue)")
        }
        if let reps = set.repsCompleted {
            let scope = set.repsScope == .each ? " each" : ""
            parts.append("× \(reps)\(scope)")
        } else if let secs = set.durationSeconds {
            let mins = secs / 60
            let rem = secs % 60
            parts.append(String(format: "%d:%02d", mins, rem))
        }
        return parts.isEmpty ? "Completed" : parts.joined(separator: " ")
    }

    private func loadHistory() async {
        isLoading = true
        defer { isLoading = false }
        do {
            history = try await container.workoutRepository.fetchExerciseHistory(exerciseId: exercise.id)
            errorMessage = nil
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }
}

private enum TimerNotificationScheduler {
    private static let identifier = "gymapp.active.timer"

    static func schedule(seconds: Int, title: String, body: String) {
        #if canImport(UserNotifications)
        let delay = TimeInterval(max(1, seconds))
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            let canNotify: Bool
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                canNotify = true
            case .notDetermined:
                canNotify = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            default:
                canNotify = false
            }
            guard canNotify else { return }

            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }
        #endif
    }

    static func cancel() {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        #endif
    }
}

// MARK: - Previews

@MainActor
private struct ActiveWorkoutPreviewHost: View {
    let initialRestTimerSeconds: Int
    @State private var container: AppContainer?
    @State private var day1Template: FullSessionTemplate?

    init(initialRestTimerSeconds: Int = 0) {
        self.initialRestTimerSeconds = initialRestTimerSeconds
    }

    var body: some View {
        Group {
            if let container, let day1Template {
                ActiveWorkoutView(
                    sessionTemplate: day1Template,
                    cycleRun: nil,
                    initialRestTimerSeconds: initialRestTimerSeconds
                )
                .environment(container)
            } else {
                ProgressView("Loading preview…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Colors.surfaceBase)
            }
        }
        .task {
            let c = try! AppContainer.makeInMemory()
            await c.bootstrap()
            if let user = c.currentUser,
               let data = try? TemplateJSONCodec.loadBundledGPPWeek1Data(),
               let cycle = try? await TemplateJSONCodec.importCycle(
                   from: data,
                   ownerUserId: user.id,
                   exerciseRepo: c.exerciseRepository,
                   programRepo: c.programRepository
               ),
               let fullCycle = try? await c.programRepository.fetchFullCycleTemplate(id: cycle.id) {
                day1Template = fullCycle.sessions.first
            }
            container = c
        }
    }
}

#Preview("Block View — Dark Mode") {
    ActiveWorkoutPreviewHost()
        .preferredColorScheme(.dark)
}

#Preview("Rest Timer Active — Dark Mode") {
    ActiveWorkoutPreviewHost(initialRestTimerSeconds: 45)
        .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type — Dark Mode") {
    ActiveWorkoutPreviewHost(initialRestTimerSeconds: 30)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility2)
}

@MainActor
private enum ExerciseHistoryPreviewFactory {
    static func populated() -> (AppContainer, Exercise, [ExerciseSessionHistory]) {
        let container = try! AppContainer.makeInMemory()
        let ex = Exercise(name: "Eccentric Goblet Squat", category: .strength, equipmentType: .dumbbellSingle, movementPattern: .squat)
        let s1Id = UUID()
        let s2Id = UUID()
        let s3Id = UUID()
        let s1 = WorkoutSession(id: s1Id, ownerUserId: UUID(), titleSnapshot: "Week 2 · Day 1", performedAt: Date().addingTimeInterval(-86400 * 2))
        let s2 = WorkoutSession(id: s2Id, ownerUserId: UUID(), titleSnapshot: "Week 1 · Day 1", performedAt: Date().addingTimeInterval(-86400 * 9))
        let empty = WorkoutSession(id: s3Id, ownerUserId: UUID(), titleSnapshot: "Week 1 · Day 2", performedAt: Date().addingTimeInterval(-86400 * 14))

        let h1 = ExerciseSessionHistory(
            session: s1,
            runNumber: 2,
            sets: [
                LoggedSet(workoutSessionId: s1Id, exerciseId: ex.id, blockLabel: "D", exerciseOrder: 0, setNumber: 1, weightValue: 65, weightUnit: .lb, repsCompleted: 6, rpeActual: 7.5, isCompleted: true),
                LoggedSet(workoutSessionId: s1Id, exerciseId: ex.id, blockLabel: "D", exerciseOrder: 0, setNumber: 2, weightValue: 75, weightUnit: .lb, repsCompleted: 6, rpeActual: 8.5, isCompleted: true)
            ]
        )
        let h2 = ExerciseSessionHistory(
            session: s2,
            runNumber: 1,
            sets: [
                LoggedSet(workoutSessionId: s2Id, exerciseId: ex.id, blockLabel: "D", exerciseOrder: 0, setNumber: 1, weightValue: 60, weightUnit: .lb, repsCompleted: 6, rpeActual: 7.0, isCompleted: true),
                LoggedSet(workoutSessionId: s2Id, exerciseId: ex.id, blockLabel: "D", exerciseOrder: 0, setNumber: 2, weightValue: 70, weightUnit: .lb, repsCompleted: 6, rpeActual: 8.0, isCompleted: true)
            ]
        )
        let h3 = ExerciseSessionHistory(
            session: empty,
            runNumber: 1,
            sets: [
                LoggedSet(workoutSessionId: s3Id, exerciseId: ex.id, blockLabel: "D", exerciseOrder: 0, setNumber: 1, weightValue: nil, weightUnit: .lb, repsCompleted: nil, isCompleted: false)
            ]
        )
        return (container, ex, [h1, h2, h3])
    }
}

#Preview("Exercise History — Dark Mode") {
    let (container, ex, history) = ExerciseHistoryPreviewFactory.populated()
    ExerciseHistorySheet(exercise: ex, displayUnit: .lb, previewHistory: history)
        .environment(container)
        .preferredColorScheme(.dark)
}

#Preview("Exercise History — Large Dynamic Type") {
    let (container, ex, history) = ExerciseHistoryPreviewFactory.populated()
    ExerciseHistorySheet(exercise: ex, displayUnit: .lb, previewHistory: history)
        .environment(container)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility2)
}
