import Persistence
import SwiftUI
import TrainingCore

public struct ActiveWorkoutView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    let sessionTemplate: FullSessionTemplate?
    let cycleRun: CycleRun?

    @State private var viewModel: ActiveWorkoutViewModel?
    @State private var isShowingExercisePicker = false
    @State private var skipTarget: ActiveExerciseGroup?
    @State private var vbtTarget: (set: LoggedSet, exercise: Exercise)?
    @State private var heightEnabledSlots: Set<ExerciseSlotKey> = []
    @State private var weightOverrideSlots: [ExerciseSlotKey: Bool] = [:]
    @State private var rpeOverrideSlots: [ExerciseSlotKey: Bool] = [:]

    // Built-in hold / rest countdown timer
    @State private var timerRemainingSeconds: Int = 0
    @State private var timerTotalSeconds: Int = 0
    @State private var timerTask: Task<Void, Never>?
    @State private var hapticCounter: Int = 0

    public init(sessionTemplate: FullSessionTemplate?, cycleRun: CycleRun?) {
        self.sessionTemplate = sessionTemplate
        self.cycleRun = cycleRun
    }

    public var body: some View {
        NavigationStack {
            Group {
                if let viewModel {
                    workoutContent(vm: viewModel)
                } else {
                    ProgressView("Preparing session…")
                }
            }
            .navigationTitle(viewModel?.session?.titleSnapshot ?? "Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        timerTask?.cancel()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Finish") {
                        Task {
                            guard let vm = viewModel else { return }
                            do {
                                try await vm.finishWorkout()
                                timerTask?.cancel()
                                dismiss()
                            } catch {
                                vm.errorMessage = "Could not finish workout: \(error.localizedDescription)"
                            }
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .onDisappear { timerTask?.cancel() }
        .sensoryFeedback(.impact(weight: .medium), trigger: hapticCounter)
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
                    viewModel = vm
                } catch {
                    vm.errorMessage = error.localizedDescription
                    viewModel = vm
                }
            }
        }
    }

    @ViewBuilder
    private func workoutContent(vm: ActiveWorkoutViewModel) -> some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if let errorMessage = vm.errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.footnote)
                            .padding(.horizontal)
                    }

                    ForEach(vm.blockGroups) { block in
                        blockCard(block: block, vm: vm)
                    }

                    Button {
                        isShowingExercisePicker = true
                    } label: {
                        Label("Add Exercise", systemImage: "plus.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.bordered)
                    .padding(.horizontal)
                }
                .padding(.vertical)
                .padding(.bottom, timerTotalSeconds > 0 ? 84 : 24)
            }

            if timerTotalSeconds > 0 {
                timerBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $isShowingExercisePicker) {
            NavigationStack {
                ExerciseLibraryView { exercise in
                    let unit = container.currentUser?.preferredWeightUnit ?? .lb
                    Task {
                        do {
                            try await vm.addExercise(exercise, defaultUnit: unit)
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
    }

    private func blockCard(block: ActiveBlockGroup, vm: ActiveWorkoutViewModel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Block \(block.label)")
                    .font(.headline)
                if block.blockType != .straight {
                    Text(block.blockType.rawValue.capitalized)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.14))
                        .foregroundStyle(Color.accentColor)
                        .clipShape(Capsule())
                }
                Spacer()
            }

            ForEach(block.exercises) { group in
                exerciseSection(group: group, vm: vm)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    @ViewBuilder
    private func exerciseSection(group: ActiveExerciseGroup, vm: ActiveWorkoutViewModel) -> some View {
        let skippedReason = vm.skippedReason(blockLabel: group.blockLabel, exerciseId: group.exercise.id)
        let firstSet = group.sets.first
        let sampleProfile = firstSet.map {
            ExerciseRecordingProfile.resolve(
                exercise: group.exercise,
                set: $0,
                prescription: group.setPrescriptions[$0.setNumber]
            )
        }
        let supportsBoxHeight = ExerciseRecordingProfile.supportsBoxHeight(exercise: group.exercise, set: firstSet)
        let showHeight = supportsBoxHeight && ((sampleProfile?.showsHeight ?? false) || heightEnabledSlots.contains(group.id))
        let showWeightOverride = weightOverrideSlots[group.id]
        let showRPEOverride = rpeOverrideSlots[group.id]
        let effectiveShowsWeight = showWeightOverride ?? (sampleProfile?.showsWeight ?? false)
        let effectiveShowsRPE = showRPEOverride ?? (sampleProfile?.showsRPE ?? false)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.exercise.name)
                        .font(.title3.weight(.semibold))
                    if let tempo = group.prescription?.tempo {
                        Text("Tempo: \(tempo)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    if let cues = group.prescription?.cues, !cues.isEmpty {
                        Text(cues)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if group.isVBTPrimary, let firstSet = group.sets.first(where: { !$0.isCompleted }) ?? group.sets.first {
                    Button {
                        vbtTarget = (firstSet, group.exercise)
                    } label: {
                        Label("Speed", systemImage: "video.badge.waveform")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                Menu {
                    Button {
                        skipTarget = group
                    } label: {
                        Label("Skip Exercise with Reason…", systemImage: "forward.end")
                    }
                    Button {
                        let unit = container.currentUser?.preferredWeightUnit ?? .lb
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
                        Button {
                            vbtTarget = (activeSet, group.exercise)
                        } label: {
                            Label("Track Speed (VBT)", systemImage: "video.badge.waveform")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .frame(width: 36, height: 36)
                }
            }

            if group.prescription?.restSeconds != nil || (group.sets.count > 1 && effectiveShowsWeight && skippedReason == nil) {
                HStack(spacing: 8) {
                    if let rest = group.prescription?.restSeconds {
                        Button {
                            startTimer(seconds: rest)
                        } label: {
                            Label("Rest Timer: \(rest)s", systemImage: "timer")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }

                    if group.sets.count > 1 && effectiveShowsWeight && skippedReason == nil {
                        let firstWeight = firstSet?.weightValue
                        let hasValidFirstWeight = (firstWeight ?? 0) > 0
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
                            if let w = firstWeight, w > 0, let unit = firstSet?.weightUnit.rawValue {
                                Label("Fill \(w.formatted(.number.precision(.fractionLength(0...2)))) \(unit) to All", systemImage: "arrow.down.to.line")
                                    .font(.caption.weight(.medium))
                            } else {
                                Label("Fill Set 1 Weight", systemImage: "arrow.down.to.line")
                                    .font(.caption.weight(.medium))
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .disabled(!hasValidFirstWeight)
                    }
                }
            }

            if let skippedReason {
                Label("Skipped — \(skippedReason)", systemImage: "forward.end.circle.fill")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.orange)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                ForEach(group.sets) { set in
                    let baseProfile = ExerciseRecordingProfile.resolve(
                        exercise: group.exercise,
                        set: set,
                        prescription: group.setPrescriptions[set.setNumber]
                    )
                    let resolvedProfile = ExerciseRecordingProfile(
                        showsWeight: showWeightOverride ?? baseProfile.showsWeight,
                        showsReps: baseProfile.showsReps,
                        showsDurationTimer: baseProfile.showsDurationTimer,
                        showsDurationInput: baseProfile.showsDurationInput,
                        showsRPE: showRPEOverride ?? baseProfile.showsRPE,
                        showsHeight: supportsBoxHeight && (baseProfile.showsHeight || heightEnabledSlots.contains(group.id))
                    )
                    setLoggerRow(
                        set: set,
                        rx: group.setPrescriptions[set.setNumber],
                        profile: resolvedProfile,
                        exercise: group.exercise,
                        vm: vm
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func setLoggerRow(
        set: LoggedSet,
        rx: SetPrescription?,
        profile: ExerciseRecordingProfile,
        exercise: Exercise,
        vm: ActiveWorkoutViewModel
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("S\(set.setNumber)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                if set.setRole != .working {
                    Text(roleDisplayName(set.setRole))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.16))
                        .clipShape(Capsule())
                }
                if let pct = rx?.loadPercentage, rx?.loadPrescriptionType == .percentTopSet {
                    Text("\(Int(pct))% Top Set")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                if rx?.isAmrap == true {
                    Text("AMRAP")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.18))
                        .foregroundStyle(.orange)
                        .clipShape(Capsule())
                }
                if set.repsScope == .each {
                    Text("Each side")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let targetRpe = rx?.targetRpe {
                    Text("Target RPE \(String(format: "%.0f", targetRpe))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let hint = rx?.loadHint, !hint.isEmpty {
                    Text(hint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let recordings = vm.vbtRecordingsBySetId[set.id], let mean = recordings.last?.meanVelocityMps {
                    Spacer()
                    Text(String(format: "%.2f m/s", mean))
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(Color.accentColor)
                }
            }

            if let prev = vm.previousReferenceText(for: set) {
                Text(prev)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                // Weight input (only shown for loaded exercises or when toggled on)
                if profile.showsWeight {
                    TextField(set.isPerHand ? "\(set.weightUnit.rawValue)/hand" : set.weightUnit.rawValue, value: Binding(
                        get: { set.weightValue },
                        set: { newVal in
                            Task { await vm.updateSet(id: set.id) { $0.weightValue = newVal } }
                        }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.decimalPad)
                    .frame(minWidth: 68)
                }

                // Duration Timer + optional actual seconds input (for mobility, isometric holds, carries, conditioning)
                if profile.showsDurationTimer {
                    let timerSeconds = rx?.targetDurationMinSec ?? set.durationSeconds ?? 30
                    let timerLabel: String = {
                        if let minS = rx?.targetDurationMinSec, let maxS = rx?.targetDurationMaxSec, maxS > minS {
                            return "\(formatTimer(minS))–\(formatTimer(maxS))"
                        }
                        return formatTimer(timerSeconds)
                    }()

                    Button {
                        startTimer(seconds: timerSeconds)
                    } label: {
                        Label(timerLabel, systemImage: "play.fill")
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    if profile.showsDurationInput {
                        TextField("\(timerSeconds)s", value: Binding(
                            get: { set.durationSeconds },
                            set: { newVal in
                                Task { await vm.updateSet(id: set.id) { $0.durationSeconds = newVal } }
                            }
                        ), format: .number)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .frame(width: 62)
                    }
                }

                // Reps input (only shown for rep-based exercises)
                if profile.showsReps {
                    TextField(rx?.targetReps.map { "\($0) reps" } ?? "reps", value: Binding(
                        get: { set.repsCompleted },
                        set: { newVal in
                            Task { await vm.updateSet(id: set.id) { $0.repsCompleted = newVal } }
                        }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numberPad)
                    .frame(width: 66)
                }

                // Actual RPE input (only shown for strength/power working sets or when prescribed/toggled on)
                if profile.showsRPE {
                    TextField("RPE", value: Binding(
                        get: { set.rpeActual },
                        set: { newVal in
                            Task { await vm.updateSet(id: set.id) { $0.rpeActual = newVal } }
                        }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.decimalPad)
                    .frame(width: 52)
                }

                // Optional box jump height (auto-shown for Box Jumps or when toggled on)
                if profile.showsHeight {
                    let defaultHeightUnit: LengthUnit = (container.currentUser?.preferredWeightUnit == .kg) ? .centimetres : .inches
                    let activeUnit = set.heightUnit ?? defaultHeightUnit
                    TextField(activeUnit.rawValue, value: Binding(
                        get: { set.heightValue },
                        set: { newVal in
                            Task {
                                await vm.updateSet(id: set.id) {
                                    $0.heightValue = newVal
                                    $0.heightUnit = $0.heightUnit ?? defaultHeightUnit
                                }
                            }
                        }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.decimalPad)
                    .frame(width: 54)
                }

                Spacer(minLength: 4)

                // 44x44pt one-tap gym-floor completion button
                Button {
                    hapticCounter += 1
                    Task {
                        do {
                            try await vm.toggleSetCompleted(setId: set.id)
                        } catch {
                            vm.errorMessage = "Could not complete set: \(error.localizedDescription)"
                        }
                    }
                } label: {
                    Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(set.isCompleted ? .green : .secondary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(set.isCompleted ? "Mark set incomplete" : "Complete set")
            }
        }
        .padding(10)
        .background(set.isCompleted ? Color.green.opacity(0.09) : Color(.tertiarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var timerBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "timer")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            Text(formatTimer(timerRemainingSeconds))
                .font(.title2.monospacedDigit().weight(.bold))
            Spacer()
            Button("Reset") {
                startTimer(seconds: timerTotalSeconds)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            Button {
                timerTask?.cancel()
                withAnimation(.spring(duration: 0.3, bounce: 0)) {
                    timerTotalSeconds = 0
                    timerRemainingSeconds = 0
                }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 6, y: 2)
        .padding()
    }

    private func startTimer(seconds: Int) {
        timerTask?.cancel()
        withAnimation(.spring(duration: 0.3, bounce: 0)) {
            timerTotalSeconds = seconds
            timerRemainingSeconds = seconds
        }
        timerTask = Task {
            while timerRemainingSeconds > 0 && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { break }
                timerRemainingSeconds = max(0, timerRemainingSeconds - 1)
                if timerRemainingSeconds == 0 {
                    hapticCounter += 1
                }
            }
        }
    }

    private func formatTimer(_ totalSeconds: Int) -> String {
        let mins = totalSeconds / 60
        let secs = totalSeconds % 60
        return String(format: "%d:%02d", mins, secs)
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
