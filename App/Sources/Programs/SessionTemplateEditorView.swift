import Persistence
import SwiftUI
import TrainingCore

public struct SessionTemplateEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let sessionId: UUID
    let viewModel: ProgramsViewModel
    let onSave: (FullSessionTemplate) async throws -> Void

    @State private var sessionTemplate: SessionTemplate?
    @State private var title: String = ""
    @State private var notes: String = ""
    @State private var blocks: [BlockWithExercises] = []
    @State private var currentBlockIndex: Int = 0
    @State private var isSessionDetailsExpanded: Bool = false

    @State private var pickingBlockId: UUID?
    @State private var pendingDeleteBlockId: UUID?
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
        let safeIndex = blocks.isEmpty ? 0 : min(currentBlockIndex, blocks.count - 1)

        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                if let errorMessage {
                    InlineBanner(
                        message: errorMessage,
                        systemImage: "exclamationmark.triangle.fill",
                        tone: .error
                    )
                }

                // Collapsible Session Details Card
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    Button {
                        if reduceMotion {
                            isSessionDetailsExpanded.toggle()
                        } else {
                            withAnimation(.snappy(duration: 0.25)) {
                                isSessionDetailsExpanded.toggle()
                            }
                        }
                    } label: {
                        HStack(spacing: Theme.Spacing.sm) {
                            Label("SESSION DETAILS", systemImage: "doc.text")
                                .font(Theme.Typography.sectionHeader)
                                .tracking(0.8)
                                .foregroundStyle(.secondary)

                            Spacer()

                            if !isSessionDetailsExpanded && !title.isEmpty {
                                Text(title)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Image(systemName: isSessionDetailsExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.tertiary)
                        }
                        .frame(minHeight: Theme.Layout.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isSessionDetailsExpanded {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            fieldLabel("SESSION TITLE", systemImage: "doc.text")
                            TextField("Session Title", text: $title)
                                .font(.body.weight(.semibold))
                                .padding(Theme.Spacing.md)
                                .frame(minHeight: 44)
                                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        }

                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            fieldLabel("NOTES", systemImage: "note.text")
                            TextField("Session Notes", text: $notes, axis: .vertical)
                                .font(.body)
                                .lineLimit(2...4)
                                .padding(Theme.Spacing.md)
                                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        }
                    }
                }
                .padding(Theme.Spacing.lg)
                .glassCard()

                if blocks.isEmpty {
                    ContentUnavailableView {
                        Label("No Blocks Yet", systemImage: "square.stack.3d.up")
                    } description: {
                        Text("Add Block A to start prescribing exercises and sets for this session.")
                    } actions: {
                        Button("Add Block A") {
                            addBlock()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, Theme.Spacing.xl)
                    .frame(maxWidth: .infinity)
                    .glassCard()
                } else {
                    blockSection(for: blocks[safeIndex])
                        .id(blocks[safeIndex].block.id)
                }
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
        .confirmationDialog(
            "Delete Block?",
            isPresented: Binding(
                get: { pendingDeleteBlockId != nil },
                set: { if !$0 { pendingDeleteBlockId = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Block", role: .destructive) {
                if let id = pendingDeleteBlockId {
                    deleteBlock(id: id)
                }
                pendingDeleteBlockId = nil
            }
            Button("Cancel", role: .cancel) {
                pendingDeleteBlockId = nil
            }
        } message: {
            Text("This removes the block and all of its exercises from this session template.")
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !blocks.isEmpty {
                blockStepperBar(safeIndex: safeIndex)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !blocks.isEmpty {
                blockNavigationBar(safeIndex: safeIndex)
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
        .hidesFloatingTabBar()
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
            .preferredColorScheme(.dark)
        }
    }

    // MARK: - Block Stepper & Bottom Navigation

    private func selectBlock(index: Int) {
        if reduceMotion {
            currentBlockIndex = index
        } else {
            withAnimation(.snappy(duration: 0.25)) {
                currentBlockIndex = index
            }
        }
    }

    private func blockStepperBar(safeIndex: Int) -> some View {
        let currentBlock = blocks[safeIndex]

        return HStack(spacing: Theme.Spacing.md) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.xs + 2) {
                    ForEach(Array(blocks.enumerated()), id: \.element.block.id) { index, blockBundle in
                        let isSelected = index == safeIndex
                        Button {
                            selectBlock(index: index)
                        } label: {
                            HStack(spacing: Theme.Spacing.xs) {
                                Circle()
                                    .fill(isSelected ? Theme.Colors.volt : Color.white.opacity(0.28))
                                    .frame(width: 6, height: 6)

                                Text(blockBundle.block.label)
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
                        .accessibilityLabel("Block \(blockBundle.block.label)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }

                    Button {
                        addBlock()
                    } label: {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.primary)
                            .frame(width: 34, height: 34)
                            .background(Theme.Colors.surfaceElevated, in: Circle())
                            .overlay(
                                Circle()
                                    .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add Block \(ProgramsViewModel.blockLabel(for: blocks.count))")
                }
            }

            Text("Block \(currentBlock.block.label) · \(safeIndex + 1)/\(blocks.count)")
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

    private func blockNavigationBar(safeIndex: Int) -> some View {
        let canGoPrevious = safeIndex > 0
        let hasNext = safeIndex < blocks.count - 1
        let nextLabel = ProgramsViewModel.blockLabel(for: blocks.count)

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
                    addBlock()
                } label: {
                    Label("Add Block \(nextLabel)", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                        .background(Theme.Colors.accentGradient, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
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

    // MARK: - Block Card

    @ViewBuilder
    private func blockSection(for blockBundle: BlockWithExercises) -> some View {
        let blockId = blockBundle.block.id

        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.sm) {
                Label("BLOCK \(blockBundle.block.label) · \(blockBundle.block.blockType.rawValue.uppercased())", systemImage: "square.stack.3d.up.fill")
                    .font(Theme.Typography.sectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    moveBlock(id: blockId, direction: -1)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(Theme.Colors.surfaceElevated, in: Circle())
                        .overlay(
                            Circle()
                                .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                        )
                        .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(blocks.first?.block.id == blockId)

                Button {
                    moveBlock(id: blockId, direction: 1)
                } label: {
                    Image(systemName: "arrow.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(Theme.Colors.surfaceElevated, in: Circle())
                        .overlay(
                            Circle()
                                .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                        )
                        .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(blocks.last?.block.id == blockId)

                Button {
                    pendingDeleteBlockId = blockId
                } label: {
                    Image(systemName: "trash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(Theme.Colors.surfaceElevated, in: Circle())
                        .overlay(
                            Circle()
                                .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                        )
                        .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete Block \(blockBundle.block.label)")
            }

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

            ForEach(Array(blockBundle.exercises.enumerated()), id: \.element.prescription.id) { index, exBundle in
                if index > 0 {
                    Rectangle()
                        .fill(Theme.Colors.hairline)
                        .frame(height: 0.5)
                }
                exerciseEditorCard(blockId: blockId, exBundle: exBundle)
            }

            Button {
                pickingBlockId = blockId
            } label: {
                Label("Add Exercise to Block \(blockBundle.block.label)", systemImage: "plus.circle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.Colors.accent)
                    .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                    .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                            .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    // MARK: - Exercise Editor

    @ViewBuilder
    private func exerciseEditorCard(blockId: UUID, exBundle: ExercisePrescriptionBundle) -> some View {
        let rxId = exBundle.prescription.id

        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.Colors.accent)
                Text(exBundle.exercise.name)
                    .font(Theme.Typography.cardTitle)
                    .foregroundStyle(.primary)
                Spacer()
                Button(role: .destructive) {
                    removeExercise(rxId: rxId, inBlockId: blockId)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .background(Theme.Colors.surfaceElevated, in: Circle())
                        .overlay(
                            Circle()
                                .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                        )
                        .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(exBundle.exercise.name)")
            }

            HStack(alignment: .top, spacing: Theme.Spacing.sm) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    fieldLabel("TEMPO", systemImage: "metronome.fill")
                    TextField("5-3-X-0", text: Binding(
                        get: { exercise(blockId: blockId, rxId: rxId)?.prescription.tempo ?? "" },
                        set: { newVal in
                            updatePrescription(blockId: blockId, rxId: rxId) { $0.tempo = newVal.isEmpty ? nil : newVal }
                        }
                    ))
                    .font(Theme.Typography.numericInput)
                    .fontDesign(.rounded)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Theme.Spacing.md)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                            .stroke(Theme.Colors.glassRim, lineWidth: 0.5)
                    )
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    fieldLabel("REST (S)", systemImage: "timer")
                    TextField("90", value: Binding(
                        get: { exercise(blockId: blockId, rxId: rxId)?.prescription.restSeconds },
                        set: { newVal in
                            updatePrescription(blockId: blockId, rxId: rxId) { $0.restSeconds = newVal }
                        }
                    ), format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(Theme.Typography.numericInput)
                    .fontDesign(.rounded)
                    .frame(width: 100, height: 44)
                    .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                            .stroke(Theme.Colors.glassRim, lineWidth: 0.5)
                    )
                }
            }

            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                fieldLabel("COACHING CUES", systemImage: "text.quote")
                TextField("5s eccentric, explode up", text: Binding(
                    get: { exercise(blockId: blockId, rxId: rxId)?.prescription.cues ?? "" },
                    set: { newVal in
                        updatePrescription(blockId: blockId, rxId: rxId) { $0.cues = newVal.isEmpty ? nil : newVal }
                    }
                ), axis: .vertical)
                .lineLimit(2...6)
                .font(.body)
                .padding(Theme.Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                        .stroke(Theme.Colors.glassRim, lineWidth: 0.5)
                )
            }

            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                fieldLabel("VIDEO / YOUTUBE URL", systemImage: "play.rectangle.fill")
                TextField("https://youtube.com/watch?v=… (optional)", text: Binding(
                    get: { exercise(blockId: blockId, rxId: rxId)?.prescription.videoURL ?? "" },
                    set: { newVal in
                        let trimmed = newVal.trimmingCharacters(in: .whitespacesAndNewlines)
                        updatePrescription(blockId: blockId, rxId: rxId) { $0.videoURL = trimmed.isEmpty ? nil : trimmed }
                    }
                ))
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body)
                .padding(.horizontal, Theme.Spacing.md)
                .frame(minHeight: 44)
                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                        .stroke(Theme.Colors.glassRim, lineWidth: 0.5)
                )
            }

            VStack(spacing: Theme.Spacing.sm) {
                ForEach(exBundle.sets, id: \.id) { setRx in
                    setRow(blockId: blockId, rxId: rxId, exercise: exBundle.exercise, setRx: setRx)
                }
            }

            HStack(spacing: Theme.Spacing.sm) {
                Button {
                    addSet(blockId: blockId, rxId: rxId, copyPrevious: false)
                } label: {
                    Label("Add Set", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, Theme.Spacing.md)
                        .frame(minHeight: 36)
                        .background(Theme.Colors.surfaceElevated, in: Capsule())
                        .overlay(
                            Capsule()
                                .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                        )
                }
                .buttonStyle(.plain)

                if !exBundle.sets.isEmpty {
                    Button {
                        addSet(blockId: blockId, rxId: rxId, copyPrevious: true)
                    } label: {
                        Label("Duplicate Last", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, Theme.Spacing.md)
                            .frame(minHeight: 36)
                            .background(Theme.Colors.surfaceElevated, in: Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
    }

    // MARK: - Set Row (Dedicated Top Row for Set + Role Picker so "Warm-up" Never Wraps)

    @ViewBuilder
    private func setRow(blockId: UUID, rxId: UUID, exercise: Exercise, setRx: SetPrescription) -> some View {
        let setId = setRx.id

        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // Row 1: Set number + single-line Role picker + Delete
            HStack(spacing: Theme.Spacing.sm) {
                Text("Set \(setRx.setNumber)")
                    .font(.body.monospacedDigit().weight(.bold))
                    .fontDesign(.rounded)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: true, vertical: false)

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
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, Theme.Spacing.sm)
                .frame(height: 36)
                .background(Theme.Colors.surfaceElevated, in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                )

                Spacer(minLength: Theme.Spacing.sm)

                Button(role: .destructive) {
                    deleteSet(blockId: blockId, rxId: rxId, setId: setId)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: Theme.Layout.minTapTarget, height: Theme.Layout.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            // Row 2: Reps/Duration + Scope/RPE (proportionally expanding & centered)
            HStack(alignment: .bottom, spacing: Theme.Spacing.sm) {
                if exercise.defaultMetric == .duration {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        fieldLabel("MIN (S)", systemImage: "stopwatch")
                        TextField("10", value: Binding(
                            get: { set(blockId: blockId, rxId: rxId, setId: setId)?.targetDurationMinSec },
                            set: { val in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.targetDurationMinSec = val } }
                        ), format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(Theme.Typography.numericInput)
                        .fontDesign(.rounded)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                                .stroke(Theme.Colors.glassRim, lineWidth: 0.5)
                        )
                    }

                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        fieldLabel("MAX (S)", systemImage: "stopwatch.fill")
                        TextField("20", value: Binding(
                            get: { set(blockId: blockId, rxId: rxId, setId: setId)?.targetDurationMaxSec },
                            set: { val in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.targetDurationMaxSec = val } }
                        ), format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(Theme.Typography.numericInput)
                        .fontDesign(.rounded)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                                .stroke(Theme.Colors.glassRim, lineWidth: 0.5)
                        )
                    }
                } else {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        fieldLabel("REPS", systemImage: "repeat")
                        TextField("8", value: Binding(
                            get: { set(blockId: blockId, rxId: rxId, setId: setId)?.targetReps },
                            set: { reps in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.targetReps = reps } }
                        ), format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(Theme.Typography.numericInput)
                        .fontDesign(.rounded)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                                .stroke(Theme.Colors.glassRim, lineWidth: 0.5)
                        )
                    }

                    Picker("Scope", selection: Binding(
                        get: { set(blockId: blockId, rxId: rxId, setId: setId)?.repsScope ?? .total },
                        set: { scope in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.repsScope = scope } }
                    )) {
                        Text("Total").tag(RepsScope.total)
                        Text("Each").tag(RepsScope.each)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, Theme.Spacing.sm)
                    .frame(height: 44)
                    .background(Theme.Colors.surfaceElevated, in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                    )
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    fieldLabel("RPE", systemImage: "gauge.medium")
                    TextField("8", value: Binding(
                        get: { set(blockId: blockId, rxId: rxId, setId: setId)?.targetRpe },
                        set: { rpe in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.targetRpe = rpe } }
                    ), format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(Theme.Typography.numericInput)
                    .fontDesign(.rounded)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                            .stroke(Theme.Colors.glassRim, lineWidth: 0.5)
                    )
                }
            }

            if exercise.defaultMetric == .duration,
               let durationHint = formattedDurationRange(
                   minSeconds: set(blockId: blockId, rxId: rxId, setId: setId)?.targetDurationMinSec,
                   maxSeconds: set(blockId: blockId, rxId: rxId, setId: setId)?.targetDurationMaxSec
               ) {
                Text("Target duration: \(durationHint)")
                    .font(.caption.monospacedDigit())
                    .fontDesign(.rounded)
                    .foregroundStyle(.secondary)
            }

            // Row 3: Load Prescription + AMRAP
            HStack(spacing: Theme.Spacing.sm) {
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
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, Theme.Spacing.sm)
                .frame(height: 36)
                .background(Theme.Colors.surfaceElevated, in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
                )

                if setRx.loadPrescriptionType != .manual {
                    TextField("%", value: Binding(
                        get: { set(blockId: blockId, rxId: rxId, setId: setId)?.loadPercentage },
                        set: { pct in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.loadPercentage = pct } }
                    ), format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(.subheadline.monospacedDigit())
                    .frame(width: 56, height: 36)
                    .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
                }

                Spacer()

                let isAmrap = set(blockId: blockId, rxId: rxId, setId: setId)?.isAmrap ?? false
                Button {
                    updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.isAmrap.toggle() }
                } label: {
                    Text("AMRAP")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isAmrap ? .black : .secondary)
                        .padding(.horizontal, Theme.Spacing.md)
                        .frame(height: 36)
                        .background(
                            isAmrap ? Theme.Colors.moderate : Theme.Colors.surfaceElevated,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                fieldLabel("LOAD HINT", systemImage: "tag.fill")
                TextField("10-20 lb each, weight optional", text: Binding(
                    get: { set(blockId: blockId, rxId: rxId, setId: setId)?.loadHint ?? "" },
                    set: { val in updateSet(blockId: blockId, rxId: rxId, setId: setId) { $0.loadHint = val.isEmpty ? nil : val } }
                ))
                .font(.subheadline)
                .padding(.horizontal, Theme.Spacing.md)
                .frame(minHeight: 40)
                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(Theme.Spacing.md)
        .background(Theme.Colors.surfaceBase, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.innerWell)
                .stroke(Theme.Colors.hairline, lineWidth: 0.5)
        )
    }

    private func formattedDurationRange(minSeconds: Int?, maxSeconds: Int?) -> String? {
        let minText = formatDurationPreview(minSeconds)
        let maxText = formatDurationPreview(maxSeconds)
        switch (minText, maxText) {
        case let (minText?, maxText?) where minText != maxText:
            return "\(minText) – \(maxText)"
        case let (minText?, _):
            return minText
        case let (_, maxText?):
            return maxText
        case (nil, nil):
            return nil
        }
    }

    private func formatDurationPreview(_ seconds: Int?) -> String? {
        guard let seconds, seconds > 0 else { return nil }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func fieldLabel(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.bold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    // MARK: - Safe ID-Based Lookups & Mutations (Preserved)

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
            if Task.isCancelled || error.isCancellation { return }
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
        selectBlock(index: max(0, blocks.count - 1))
    }

    private func moveBlock(id: UUID, direction: Int) {
        guard let idx = blocks.firstIndex(where: { $0.block.id == id }) else { return }
        let target = idx + direction
        guard blocks.indices.contains(target) else { return }
        blocks.swapAt(idx, target)
        blocks = ProgramsViewModel.relabelBlocks(blocks)
        selectBlock(index: target)
    }

    private func deleteBlock(id: UUID) {
        blocks.removeAll { $0.block.id == id }
        blocks = ProgramsViewModel.relabelBlocks(blocks)
        currentBlockIndex = blocks.isEmpty ? 0 : min(currentBlockIndex, blocks.count - 1)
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

// MARK: - Previews

@MainActor
private struct SessionEditorPreviewHost: View {
    @State private var container: AppContainer?
    @State private var sessionId: UUID?
    @State private var vm: ProgramsViewModel?

    var body: some View {
        NavigationStack {
            if let container, let sessionId, let vm {
                SessionTemplateEditorView(sessionId: sessionId, viewModel: vm) { _ in }
                    .environment(container)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Colors.surfaceBase)
            }
        }
        .task {
            let c = try! AppContainer.makeInMemory()
            await c.bootstrap()
            if let user = c.currentUser {
                let programsVM = ProgramsViewModel(
                    programRepository: c.programRepository,
                    exerciseRepository: c.exerciseRepository,
                    workoutRepository: c.workoutRepository,
                    ownerUserId: user.id
                )
                if let data = try? TemplateJSONCodec.loadBundledGPPWeek1Data(),
                   let cycle = try? await TemplateJSONCodec.importCycle(
                       from: data,
                       ownerUserId: user.id,
                       exerciseRepo: c.exerciseRepository,
                       programRepo: c.programRepository
                   ),
                   let fullCycle = try? await c.programRepository.fetchFullCycleTemplate(id: cycle.id) {
                    sessionId = fullCycle.sessions.first?.session.id
                }
                vm = programsVM
            }
            container = c
        }
    }
}

#Preview("Session Editor — Dark Mode") {
    SessionEditorPreviewHost()
        .preferredColorScheme(.dark)
}

#Preview("Session Editor — Large Dynamic Type") {
    SessionEditorPreviewHost()
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility2)
}
