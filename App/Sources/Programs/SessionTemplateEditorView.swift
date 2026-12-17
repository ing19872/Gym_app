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

    @State private var pickingBlockIndex: Int?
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

            ForEach(blocks.indices, id: \.self) { blockIdx in
                blockSection(at: blockIdx)
            }
            .onMove { from, to in
                blocks.move(fromOffsets: from, toOffset: to)
                blocks = ProgramsViewModel.relabelBlocks(blocks)
            }
            .onDelete { offsets in
                blocks.remove(atOffsets: offsets)
                blocks = ProgramsViewModel.relabelBlocks(blocks)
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
            ToolbarItemGroup(placement: .topBarTrailing) {
                EditButton()
                Button(savedNotice ? "Saved ✓" : "Save") {
                    Task { await saveSession() }
                }
                .fontWeight(.semibold)
            }
        }
        .task { await load() }
        .sheet(isPresented: Binding(
            get: { pickingBlockIndex != nil },
            set: { if !$0 { pickingBlockIndex = nil } }
        )) {
            NavigationStack {
                ExerciseLibraryView { selectedExercise in
                    if let idx = pickingBlockIndex {
                        addExercise(selectedExercise, toBlockAt: idx)
                    }
                    pickingBlockIndex = nil
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { pickingBlockIndex = nil }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func blockSection(at blockIdx: Int) -> some View {
        let blockBundle = blocks[blockIdx]

        Section {
            Picker("Block Style", selection: Binding(
                get: { blocks[blockIdx].block.blockType },
                set: { newType in
                    var b = blocks[blockIdx].block
                    b.blockType = newType
                    blocks[blockIdx] = BlockWithExercises(block: b, exercises: blocks[blockIdx].exercises)
                }
            )) {
                Text("Straight").tag(BlockType.straight)
                Text("Superset").tag(BlockType.superset)
                Text("Circuit").tag(BlockType.circuit)
            }
            .pickerStyle(.segmented)

            ForEach(blockBundle.exercises.indices, id: \.self) { exIdx in
                exerciseEditorCard(blockIdx: blockIdx, exIdx: exIdx)
            }

            Button {
                pickingBlockIndex = blockIdx
            } label: {
                Label("Add Exercise to Block \(blockBundle.block.label)", systemImage: "plus.circle")
            }
        } header: {
            Text("Block \(blockBundle.block.label) · \(blockBundle.block.blockType.rawValue.capitalized)")
        }
    }

    @ViewBuilder
    private func exerciseEditorCard(blockIdx: Int, exIdx: Int) -> some View {
        let exBundle = blocks[blockIdx].exercises[exIdx]

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(exBundle.exercise.name)
                    .font(.headline)
                Spacer()
                Button(role: .destructive) {
                    removeExercise(at: exIdx, inBlock: blockIdx)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }

            HStack(spacing: 12) {
                TextField("Tempo (e.g. 5-3-X-0)", text: Binding(
                    get: { blocks[blockIdx].exercises[exIdx].prescription.tempo ?? "" },
                    set: { newVal in
                        updatePrescription(blockIdx: blockIdx, exIdx: exIdx) { $0.tempo = newVal.isEmpty ? nil : newVal }
                    }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.caption)

                TextField("Rest (s)", value: Binding(
                    get: { blocks[blockIdx].exercises[exIdx].prescription.restSeconds },
                    set: { newVal in
                        updatePrescription(blockIdx: blockIdx, exIdx: exIdx) { $0.restSeconds = newVal }
                    }
                ), format: .number)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.numberPad)
                .frame(width: 82)
                .font(.caption)
            }

            TextField("Coaching cues (e.g. 5s eccentric, explode up)", text: Binding(
                get: { blocks[blockIdx].exercises[exIdx].prescription.cues ?? "" },
                set: { newVal in
                    updatePrescription(blockIdx: blockIdx, exIdx: exIdx) { $0.cues = newVal.isEmpty ? nil : newVal }
                }
            ))
            .textFieldStyle(.roundedBorder)
            .font(.caption)

            // Per-Set Prescriptions
            ForEach(exBundle.sets.indices, id: \.self) { setIdx in
                setRow(blockIdx: blockIdx, exIdx: exIdx, setIdx: setIdx)
            }

            HStack(spacing: 12) {
                Button {
                    addSet(blockIdx: blockIdx, exIdx: exIdx, copyPrevious: false)
                } label: {
                    Label("Add Set", systemImage: "plus")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)

                if !exBundle.sets.isEmpty {
                    Button {
                        addSet(blockIdx: blockIdx, exIdx: exIdx, copyPrevious: true)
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
    private func setRow(blockIdx: Int, exIdx: Int, setIdx: Int) -> some View {
        let setRx = blocks[blockIdx].exercises[exIdx].sets[setIdx]

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Set \(setRx.setNumber)")
                    .font(.caption.weight(.bold))
                    .frame(width: 42, alignment: .leading)

                Picker("Role", selection: Binding(
                    get: { setRx.setRole },
                    set: { role in updateSet(blockIdx: blockIdx, exIdx: exIdx, setIdx: setIdx) { $0.setRole = role } }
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

                TextField("Reps", value: Binding(
                    get: { setRx.targetReps },
                    set: { reps in updateSet(blockIdx: blockIdx, exIdx: exIdx, setIdx: setIdx) { $0.targetReps = reps } }
                ), format: .number)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.numberPad)
                .frame(width: 54)
                .font(.caption)

                Picker("Scope", selection: Binding(
                    get: { setRx.repsScope },
                    set: { scope in updateSet(blockIdx: blockIdx, exIdx: exIdx, setIdx: setIdx) { $0.repsScope = scope } }
                )) {
                    Text("Total").tag(RepsScope.total)
                    Text("Each").tag(RepsScope.each)
                }
                .labelsHidden()
                .pickerStyle(.menu)

                Spacer()

                Button(role: .destructive) {
                    deleteSet(blockIdx: blockIdx, exIdx: exIdx, setIdx: setIdx)
                } label: {
                    Image(systemName: "minus.circle")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }

            HStack(spacing: 8) {
                TextField("RPE", value: Binding(
                    get: { setRx.targetRpe },
                    set: { rpe in updateSet(blockIdx: blockIdx, exIdx: exIdx, setIdx: setIdx) { $0.targetRpe = rpe } }
                ), format: .number)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.decimalPad)
                .frame(width: 56)
                .font(.caption)

                Picker("Load", selection: Binding(
                    get: { setRx.loadPrescriptionType },
                    set: { loadType in updateSet(blockIdx: blockIdx, exIdx: exIdx, setIdx: setIdx) { $0.loadPrescriptionType = loadType } }
                )) {
                    Text("Manual").tag(LoadPrescriptionType.manual)
                    Text("% Top Set").tag(LoadPrescriptionType.percentTopSet)
                    Text("% 1RM").tag(LoadPrescriptionType.percent1RM)
                }
                .labelsHidden()
                .pickerStyle(.menu)

                if setRx.loadPrescriptionType != .manual {
                    TextField("%", value: Binding(
                        get: { setRx.loadPercentage },
                        set: { pct in updateSet(blockIdx: blockIdx, exIdx: exIdx, setIdx: setIdx) { $0.loadPercentage = pct } }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.decimalPad)
                    .frame(width: 54)
                    .font(.caption)
                }

                Toggle("AMRAP", isOn: Binding(
                    get: { setRx.isAmrap },
                    set: { amrap in updateSet(blockIdx: blockIdx, exIdx: exIdx, setIdx: setIdx) { $0.isAmrap = amrap } }
                ))
                .toggleStyle(.button)
                .font(.caption2)
            }
        }
        .padding(8)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Mutations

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
        let block = BlockTemplate(
            sessionTemplateId: session.id,
            label: label,
            orderIndex: blocks.count,
            blockType: .straight
        )
        blocks.append(BlockWithExercises(block: block, exercises: []))
    }

    private func addExercise(_ exercise: Exercise, toBlockAt blockIdx: Int) {
        let block = blocks[blockIdx].block
        var exercises = blocks[blockIdx].exercises
        let rx = ExercisePrescription(
            blockTemplateId: block.id,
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
        blocks[blockIdx] = BlockWithExercises(block: block, exercises: exercises)
    }

    private func removeExercise(at exIdx: Int, inBlock blockIdx: Int) {
        var exercises = blocks[blockIdx].exercises
        exercises.remove(at: exIdx)
        let reordered = exercises.enumerated().map { idx, item in
            var rx = item.prescription
            rx.orderIndex = idx
            return ExercisePrescriptionBundle(prescription: rx, exercise: item.exercise, sets: item.sets)
        }
        blocks[blockIdx] = BlockWithExercises(block: blocks[blockIdx].block, exercises: reordered)
    }

    private func updatePrescription(blockIdx: Int, exIdx: Int, mutate: (inout ExercisePrescription) -> Void) {
        var exercises = blocks[blockIdx].exercises
        var rx = exercises[exIdx].prescription
        mutate(&rx)
        exercises[exIdx] = ExercisePrescriptionBundle(prescription: rx, exercise: exercises[exIdx].exercise, sets: exercises[exIdx].sets)
        blocks[blockIdx] = BlockWithExercises(block: blocks[blockIdx].block, exercises: exercises)
    }

    private func addSet(blockIdx: Int, exIdx: Int, copyPrevious: Bool) {
        var exercises = blocks[blockIdx].exercises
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
                targetReps: 8,
                repsScope: item.exercise.isUnilateral ? .each : .total
            )
        }
        sets.append(newSet)
        exercises[exIdx] = ExercisePrescriptionBundle(prescription: item.prescription, exercise: item.exercise, sets: sets)
        blocks[blockIdx] = BlockWithExercises(block: blocks[blockIdx].block, exercises: exercises)
    }

    private func updateSet(blockIdx: Int, exIdx: Int, setIdx: Int, mutate: (inout SetPrescription) -> Void) {
        var exercises = blocks[blockIdx].exercises
        let item = exercises[exIdx]
        var sets = item.sets
        mutate(&sets[setIdx])
        exercises[exIdx] = ExercisePrescriptionBundle(prescription: item.prescription, exercise: item.exercise, sets: sets)
        blocks[blockIdx] = BlockWithExercises(block: blocks[blockIdx].block, exercises: exercises)
    }

    private func deleteSet(blockIdx: Int, exIdx: Int, setIdx: Int) {
        var exercises = blocks[blockIdx].exercises
        let item = exercises[exIdx]
        var sets = item.sets
        sets.remove(at: setIdx)
        for i in sets.indices {
            sets[i].setNumber = i + 1
        }
        exercises[exIdx] = ExercisePrescriptionBundle(prescription: item.prescription, exercise: item.exercise, sets: sets)
        blocks[blockIdx] = BlockWithExercises(block: blocks[blockIdx].block, exercises: exercises)
    }

    private func saveSession() async {
        guard var session = sessionTemplate else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = ProgramsError.emptyName.localizedDescription
            return
        }
        session.title = trimmed
        session.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes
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
