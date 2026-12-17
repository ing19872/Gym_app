import SwiftUI
import TrainingCore

public struct CreateExerciseSheet: View {
    @Environment(\.dismiss) private var dismiss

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

    public init(viewModel: ExerciseLibraryViewModel, onCreated: ((Exercise) -> Void)? = nil) {
        self.viewModel = viewModel
        self.onCreated = onCreated
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Exercise Name", text: $name)
                        .autocorrectionDisabled()

                    Picker("Category", selection: $category) {
                        ForEach(ExerciseCategory.allCases, id: \.self) { item in
                            Text(item.displayName).tag(item)
                        }
                    }

                    Picker("Equipment", selection: $equipmentType) {
                        ForEach(EquipmentType.allCases, id: \.self) { item in
                            Text(item.displayName).tag(item)
                        }
                    }

                    Picker("Movement Pattern", selection: $movementPattern) {
                        ForEach(MovementPattern.allCases, id: \.self) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                }

                Section("Logging") {
                    Toggle("Unilateral (Left / Right)", isOn: $isUnilateral)

                    Picker("Default Metric", selection: $defaultMetric) {
                        Text("Reps").tag(MetricType.reps)
                        Text("Duration").tag(MetricType.duration)
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Picker("Camera Tracking Mode", selection: $defaultVbtMode) {
                        ForEach(VBTMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .onChange(of: defaultVbtMode) { _, newMode in
                        if newMode == .none {
                            vbtProfile = .none
                        } else if vbtProfile == .none {
                            vbtProfile = .standardStrength
                        }
                    }

                    if defaultVbtMode != .none {
                        Picker("Velocity Profile", selection: $vbtProfile) {
                            Text(VBTProfile.standardStrength.displayName).tag(VBTProfile.standardStrength)
                            Text(VBTProfile.olympicPull.displayName).tag(VBTProfile.olympicPull)
                            Text(VBTProfile.jump.displayName).tag(VBTProfile.jump)
                        }
                    }
                } header: {
                    Text("Velocity Tracking (VBT)")
                } footer: {
                    Text("Enable on maximal-intent strength, Olympic, and jump movements to surface the camera speed button automatically.")
                }

                Section("Coaching Notes") {
                    TextField("Optional cues or setup notes", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("New Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func save() async {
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
            errorMessage = error.localizedDescription
        }
    }
}
