import Persistence
import SwiftUI
import TrainingCore

public struct SessionTemplateEditorView: View {
    @Environment(\.dismiss) private var dismiss

    let sessionId: UUID
    let viewModel: ProgramsViewModel
    let onSave: (FullSessionTemplate) async throws -> Void

    @State private var sessionTemplate: SessionTemplate?
    @State private var title: String = ""
    @State private var notes: String = ""
    @State private var blocks: [BlockWithExercises] = []

    @State private var pickingBlockId: UUID?
    @State private var errorMessage: String?
    @State private var savedNotice = false

    public init(
        sessionId: UUID,
        viewModel: ProgramsViewModel,
        onSave: @escaping (FullSessionTemplate) async throws -> Void
    ) {
        self.sessionId = sessionId
        self.viewModel = viewModel
        self.onSave = onSave
    }

    public var body: some View {
        Form {
            if let errorMessage {
                Section {
                    Text(errorMessage).foregroundStyle(.red).font(.footnote)
                }
            }

            Section("Session") {
                TextField("Session Title", text: $title)
                TextField("Session Notes", text: $notes, axis: .vertical)
                    .lineLimit(2...3)
            }

            ForEach(blocks, id: \.block.id) { blockBundle in
                blockSection(for: blockBundle)
            }

            Section {
                Button {
                    addBlock()
                } label: {
                    Label("Add Lettered Block (\(ProgramsViewModel.blockLabel(for: blocks.count)))", systemImage: "plus.rectangle.on.folder")
                        .fontWeight(.medium)
                }
            }
        }
        .navigationTitle(title.isEmpty ? "Edit Session" : title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(savedNotice ? "Saved ✓" : "Save") {
                    Task { await saveSession() }
                }
                .fontWeight(.semibold)
            }
        }
        .task { await load() }
        .sheet(isPresented: Binding(
            get: { pickingBlockId != nil },
            set: { if !$0 { pickingBlockId = nil } }
        )) {
            NavigationStack {
                ExerciseLibraryView { selectedExercise in
                    if let blockId = pickingBlockId {
                        addExercise(selectedExercise, toBlockId: blockId)
                    }
                    pickingBlockId = nil
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { pickingBlockId = nil }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func blockSection(for blockBundle: BlockWithExercises) -> some View {
        let blockId = blockBundle.block.id

        Section {
            Picker("Block Style", selection: Binding(
                get: { block(id: blockId)?.block.blockType ?? .straight },
                set: { newType in
                    updateBlock(id: blockId) { b in
                        var updated = b.block
                        updated.blockType = newType
                        b = BlockWithExercises(block: updated, exercises: b.exercises)
                    }
                }
            )) {
                Text("Straight").tag(BlockType.straight)
                Text("Superset").tag(BlockType.superset)
                Text("Circuit").tag(BlockType.circuit)
            }
            .pickerStyle(.segmented)

            ForEach(blockBundle.exercises, id: \.prescription.id) { exBundle in
                exerciseEditorCard(blockId: blockId, exBundle: exBundle)
            }

            Button {
                pickingBlockId = blockId
            } label: {
                Label("Add Exercise to Block \(blockBundle.block.label)", systemImage: "plus.circle")
            }
        } header: {
            HStack {
                Text("Block \(blockBundle.block.label) · \(blockBundle.block.blockType.rawValue.capitalized)")
                Spacer()
                Button {
                    moveBlock(id: blockId, direction: -1)
                } label: {
                    Image(systemName: "arrow.up")
                }
                .disabled(blocks.first?.block.id == blockId)

                Button {
                    moveBlock(id: blockId, direction: 1)
                } label: {
                    Image(systemName: "arrow.down")
                }
                .disabled(blocks.last?.block.id == blockId)

                Button(role: .destructive) {
                    deleteBlock(id: blockId)
                } label: {
                    Image(systemName: "trash")
                }
            }
            .buttonStyle(.borderless)
            .font(.caption)
        }
    }

    @ViewBuilder
    private func exerciseEditorCard(blockId: UUID, exBundle: ExercisePrescriptionBundle) -> some View {
        let rxId = exBundle.prescription.id

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(exBundle.exercise.name)
                    .font(.headline)
                Spacer()
                Button(role: .destructive) {
                    removeExercise(rxId: rxId, inBlockId: blockId)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }

            HStack(spacing: 12) {
                TextField("Tempo (e.g. 5-3-X-0)", text: Binding(
                    get: { exercise(blockId: blockId, rxId: rxId)?.prescription.tempo ?? "" },
                    set: { newVal in
                        updatePrescription(blockId: blockId, rxId: rxId) { $0.tempo = newVal.isEmpty ? nil : newVal }
                    }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.caption)

                TextField("Rest (s)", value: Binding(
                    get: { exercise(blockId: blockId, rxId: rxId)?.prescription.restSeconds },
                    set: { newVal in
                        updatePrescription(blockId: blockId, rxId: rxId) { $0.restSeconds = newVal }
                    }
                ), format: .number)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.numberPad)
                .frame(width: 82)
                .font(.caption)
            }

            TextField("Coaching cues (e.g. 5s eccentric, explode up)", text: Binding(
                get: { exercise(blockId: blockId, rxId: rxId)?.prescription.cues ?? "" },
                set: { newVal in
                    updatePrescription(blockId: blockId, rxId: rxId) { $0.cues = newVal.isEmpty ? nil : newVal }
                }
            ))
            .textFieldStyle(.roundedBorder)
            .font(.caption)

            ForEach(exBundle.sets, id: \.id) { setRx in
                setRow(blockId: blockId, rxId: rxId, exercise: exBundle.exercise, setRx: setRx)
            }

            HStack(spacing: 12) {
                Button {
                    addSet(blockId: blockId, rxId: rxId, copyPrevious: false)
                } label: {
                    Label("Add Set", systemImage: "plus")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)

                if !exBundle.sets.isEmpty {
                    Button {
                        addSet(blockId: blockId, rxId: rxId, copyPrevious: true)
                    } label: {
                        Label("Duplicate Last", systemImage: "doc.on.doc")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func setRow(blockId: UUID, rxId: UUID, exercise: Exercise, setRx: SetPrescription) -> some View {
        let setId = setRx.id

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Set \(setRx.setNumber)")
                    .font(.caption.weight(.bold))
                    .frame(width: 42, alignment: .leading)

                Picker("Role", selection: Binding(
                    get: { set(blockId: blockId, rxId: rxId, setId: setId)?.setRole ?? .working },
                    set: { role in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.setRole = role } }
                )) {
                    Text("Work").tag(SetRole.working)
                    Text("Warm-up").tag(SetRole.warmup)
                    Text("Build").tag(SetRole.build)
                    Text("Top RM").tag(SetRole.topSetRM)
                    Text("Back-off").tag(SetRole.backoff)
                    Text("Hard").tag(SetRole.hard)
                    Text("Bar Only").tag(SetRole.barOnly)
                    Text("BW Only").tag(SetRole.bwOnly)
                }
                .labelsHidden()
                .pickerStyle(.menu)

                if exercise.defaultMetric == .duration {
                    TextField("Min s", value: Binding(
                        get: { set(blockId: blockId, rxId: rxId, setId: setId)?.targetDurationMinSec },
                        set: { val in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.targetDurationMinSec = val } }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numberPad)
                    .frame(width: 54)
                    .font(.caption)

                    TextField("Max s", value: Binding(
                        get: { set(blockId: blockId, rxId: rxId, setId: setId)?.targetDurationMaxSec },
                        set: { val in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.targetDurationMaxSec = val } }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numberPad)
                    .frame(width: 54)
                    .font(.caption)
                } else {
                    TextField("Reps", value: Binding(
                        get: { set(blockId: blockId, rxId: rxId, setId: setId)?.targetReps },
                        set: { reps in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.targetReps = reps } }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numberPad)
                    .frame(width: 54)
                    .font(.caption)

                    Picker("Scope", selection: Binding(
                        get: { set(blockId: blockId, rxId: rxId, setId: setId)?.repsScope ?? .total },
                        set: { scope in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.repsScope = scope } }
                    )) {
                        Text("Total").tag(RepsScope.total)
                        Text("Each").tag(RepsScope.each)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                Spacer()

                Button(role: .destructive) {
                    deleteSet(blockId: blockId, rxId: rxId, setId: setId)
                } label: {
                    Image(systemName: "minus.circle")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }

            HStack(spacing: 8) {
                TextField("RPE", value: Binding(
                    get: { set(blockId: blockId, rxId: rxId, setId: setId)?.targetRpe },
                    set: { rpe in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.targetRpe = rpe } }
                ), format: .number)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.decimalPad)
                .frame(width: 54)
                .font(.caption)

                Picker("Load", selection: Binding(
                    get: { set(blockId: blockId, rxId: rxId, setId: setId)?.loadPrescriptionType ?? .manual },
                    set: { loadType in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.loadPrescriptionType = loadType } }
                )) {
                    Text("Manual").tag(LoadPrescriptionType.manual)
                    Text("% Top Set").tag(LoadPrescriptionType.percentTopSet)
                    Text("% 1RM").tag(LoadPrescriptionType.percent1RM)
                }
                .labelsHidden()
                .pickerStyle(.menu)

                if setRx.loadPrescriptionType != .manual {
                    TextField("%", value: Binding(
                        get: { set(blockId: blockId, rxId: rxId, setId: setId)?.loadPercentage },
                        set: { pct in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.loadPercentage = pct } }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.decimalPad)
                    .frame(width: 52)
                    .font(.caption)
                }

                Toggle("AMRAP", isOn: Binding(
                    get: { set(blockId: blockId, rxId: rxId, setId: setId)?.isAmrap ?? false },
                    set: { amrap in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.isAmrap = amrap } }
                ))
                .toggleStyle(.button)
                .font(.caption2)
            }

            TextField("Load hint (e.g. 10-20 lb each, weight optional)", text: Binding(
                get: { set(blockId: blockId, rxId: rxId, setId: setId)?.loadHint ?? "" },
                set: { val in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.loadHint = val.isEmpty ? nil : val } }
            ))
            .textFieldStyle(.roundedBorder)
            .font(.caption2)
        }
        .padding(8)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Safe ID-Based Lookups & Mutations

    private func block(id: UUID) -> BlockWithExercises? {
        blocks.first { $0.block.id == id }
    }

    private func exercise(blockId: UUID, rxId: UUID) -> ExercisePrescriptionBundle? {
        block(id: blockId)?.exercises.first { $0.prescription.id == rxId }
    }

    private func set(blockId: UUID, rxId: UUID, setId: UUID) -> SetPrescription? {
        exercise(blockId: blockId, rxId: rxId)?.sets.first { $0.id == setId }
    }

    private func updateBlock(id: UUID, mutate: (inout BlockWithExercises) -> Void) {
        guard let idx = blocks.firstIndex(where: { $0.block.id == id }) else { return }
        mutate(&blocks[idx])
    }

    private func load() async {
        do {
            guard let full = try await viewModel.loadFullSession(id: sessionId) else { return }
            sessionTemplate = full.session
            title = full.session.title
            notes = full.session.notes ?? ""
            blocks = full.blocks
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func addBlock() {
        guard let session = sessionTemplate else { return }
        let label = ProgramsViewModel.blockLabel(for: blocks.count)
        let newBlock = BlockTemplate(
            sessionTemplateId: session.id,
            label: label,
            orderIndex: blocks.count,
            blockType: .straight
        )
        blocks.append(BlockWithExercises(block: newBlock, exercises: []))
    }

    private func moveBlock(id: UUID, direction: Int) {
        guard let idx = blocks.firstIndex(where: { $0.block.id == id }) else { return }
        let target = idx + direction
        guard blocks.indices.contains(target) else { return }
        blocks.swapAt(idx, target)
        blocks = ProgramsViewModel.relabelBlocks(blocks)
    }

    private func deleteBlock(id: UUID) {
        blocks.removeAll { $0.block.id == id }
        blocks = ProgramsViewModel.relabelBlocks(blocks)
    }

    private func addExercise(_ exercise: Exercise, toBlockId blockId: UUID) {
        updateBlock(id: blockId) { bundle in
            var exercises = bundle.exercises
            let rx = ExercisePrescription(
                blockTemplateId: bundle.block.id,
                exerciseId: exercise.id,
                orderIndex: exercises.count
            )
            let defaultSet = SetPrescription(
                exercisePrescriptionId: rx.id,
                setNumber: 1,
                setRole: .working,
                targetReps: exercise.defaultMetric == .reps ? 8 : nil,
                repsScope: exercise.isUnilateral ? .each : .total,
                targetDurationMinSec: exercise.defaultMetric == .duration ? 30 : nil
            )
            exercises.append(ExercisePrescriptionBundle(prescription: rx, exercise: exercise, sets: [defaultSet]))
            bundle = BlockWithExercises(block: bundle.block, exercises: exercises)
        }
    }

    private func removeExercise(rxId: UUID, inBlockId blockId: UUID) {
        updateBlock(id: blockId) { bundle in
            var exercises = bundle.exercises
            exercises.removeAll { $0.prescription.id == rxId }
            let reordered = exercises.enumerated().map { idx, item in
                var rx = item.prescription
                rx.orderIndex = idx
                return ExercisePrescriptionBundle(prescription: rx, exercise: item.exercise, sets: item.sets)
            }
            bundle = BlockWithExercises(block: bundle.block, exercises: reordered)
        }
    }

    private func updatePrescription(blockId: UUID, rxId: UUID, mutate: (inout ExercisePrescription) -> Void) {
        updateBlock(id: blockId) { bundle in
            var exercises = bundle.exercises
            guard let exIdx = exercises.firstIndex(where: { $0.prescription.id == rxId }) else { return }
            var rx = exercises[exIdx].prescription
            mutate(&rx)
            exercises[exIdx] = ExercisePrescriptionBundle(prescription: rx, exercise: exercises[exIdx].exercise, sets: exercises[exIdx].sets)
            bundle = BlockWithExercises(block: bundle.block, exercises: exercises)
        }
    }

    private func addSet(blockId: UUID, rxId: UUID, copyPrevious: Bool) {
        updateBlock(id: blockId) { bundle in
            var exercises = bundle.exercises
            guard let exIdx = exercises.firstIndex(where: { $0.prescription.id == rxId }) else { return }
            let item = exercises[exIdx]
            var sets = item.sets
            let nextNum = sets.count + 1
            let newSet: SetPrescription
            if copyPrevious, let prev = sets.last {
                newSet = SetPrescription(
                    exercisePrescriptionId: item.prescription.id,
                    setNumber: nextNum,
                    setRole: prev.setRole,
                    targetReps: prev.targetReps,
                    repsScope: prev.repsScope,
                    isAmrap: prev.isAmrap,
                    targetDurationMinSec: prev.targetDurationMinSec,
                    targetDurationMaxSec: prev.targetDurationMaxSec,
                    targetRpe: prev.targetRpe,
                    loadPrescriptionType: prev.loadPrescriptionType,
                    loadPercentage: prev.loadPercentage,
                    loadHint: prev.loadHint
                )
            } else {
                newSet = SetPrescription(
                    exercisePrescriptionId: item.prescription.id,
                    setNumber: nextNum,
                    setRole: .working,
                    targetReps: item.exercise.defaultMetric == .reps ? 8 : nil,
                    repsScope: item.exercise.isUnilateral ? .each : .total,
                    targetDurationMinSec: item.exercise.defaultMetric == .duration ? 30 : nil
                )
            }
            sets.append(newSet)
            exercises[exIdx] = ExercisePrescriptionBundle(prescription: item.prescription, exercise: item.exercise, sets: sets)
            bundle = BlockWithExercises(block: bundle.block, exercises: exercises)
        }
    }

    private func updateSet(blockId: UUID, rxId: UUID, setId: UUID, mutate: (inout SetPrescription) -> Void) {
        updateBlock(id: blockId) { bundle in
            var exercises = bundle.exercises
            guard let exIdx = exercises.firstIndex(where: { $0.prescription.id == rxId }) else { return }
            let item = exercises[exIdx]
            var sets = item.sets
            guard let setIdx = sets.firstIndex(where: { $0.id == setId }) else { return }
            mutate(&sets[setIdx])
            exercises[exIdx] = ExercisePrescriptionBundle(prescription: item.prescription, exercise: item.exercise, sets: sets)
            bundle = BlockWithExercises(block: bundle.block, exercises: exercises)
        }
    }

    private func deleteSet(blockId: UUID, rxId: UUID, setId: UUID) {
        updateBlock(id: blockId) { bundle in
            var exercises = bundle.exercises
            guard let exIdx = exercises.firstIndex(where: { $0.prescription.id == rxId }) else { return }
            let item = exercises[exIdx]
            var sets = item.sets
            sets.removeAll { $0.id == setId }
            for i in sets.indices {
                sets[i].setNumber = i + 1
            }
            exercises[exIdx] = ExercisePrescriptionBundle(prescription: item.prescription, exercise: item.exercise, sets: sets)
            bundle = BlockWithExercises(block: bundle.block, exercises: exercises)
        }
    }

    private func saveSession() async {
        guard var session = sessionTemplate else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = ProgramsError.emptyName.localizedDescription
            return
        }
        session.title = trimmed
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        session.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
        let relabelled = ProgramsViewModel.relabelBlocks(blocks)
        blocks = relabelled

        do {
            try await onSave(FullSessionTemplate(session: session, blocks: relabelled))
            errorMessage = nil
            withAnimation(.spring(duration: 0.3, bounce: 0)) {
                savedNotice = true
            }
            try? await Task.sleep(for: .seconds(1.2))
            savedNotice = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
