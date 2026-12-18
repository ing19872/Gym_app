import Foundation
import Observation
import Persistence
import TrainingCore

public enum CreateExerciseError: LocalizedError, Equatable, Sendable {
    case emptyName
    case duplicateName(String)

    public var errorDescription: String? {
        switch self {
        case .emptyName:
            return "Please enter an exercise name."
        case .duplicateName(let name):
            return "\"\(name)\" already exists in your exercise library."
        }
    }
}

@MainActor
@Observable
public final class ExerciseLibraryViewModel {
    private let exerciseRepository: any ExerciseRepository
    private let ownerUserId: UUID?

    public private(set) var exercises: [Exercise] = []
    public private(set) var isLoading: Bool = false
    public private(set) var errorMessage: String?

    public var searchText: String = ""
    public var selectedCategory: ExerciseCategory?
    public var selectedEquipment: EquipmentType?
    public var vbtOnly: Bool = false

    public var hasActiveFilters: Bool {
        selectedCategory != nil || selectedEquipment != nil || vbtOnly
    }

    public init(exerciseRepository: any ExerciseRepository, ownerUserId: UUID?) {
        self.exerciseRepository = exerciseRepository
        self.ownerUserId = ownerUserId
    }

    public func loadExercises() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            exercises = try await exerciseRepository.fetchAll(
                search: trimmedSearch.isEmpty ? nil : trimmedSearch,
                category: selectedCategory,
                equipment: selectedEquipment,
                vbtOnly: vbtOnly
            )
            errorMessage = nil
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            errorMessage = error.localizedDescription
        }
    }

    public func clearFilters() {
        selectedCategory = nil
        selectedEquipment = nil
        vbtOnly = false
    }

    @discardableResult
    public func createCustomExercise(
        name: String,
        category: ExerciseCategory,
        equipmentType: EquipmentType,
        movementPattern: MovementPattern,
        isUnilateral: Bool,
        defaultMetric: MetricType,
        defaultVbtMode: VBTMode,
        vbtProfile: VBTProfile,
        notes: String?
    ) async throws -> Exercise {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw CreateExerciseError.emptyName
        }
        if let existing = try await exerciseRepository.findByName(trimmedName) {
            throw CreateExerciseError.duplicateName(existing.name)
        }

        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedProfile: VBTProfile = (defaultVbtMode == .none) ? .none : (vbtProfile == .none ? .standardStrength : vbtProfile)
        let now = Date()

        let created = Exercise(
            ownerUserId: ownerUserId,
            name: trimmedName,
            category: category,
            equipmentType: equipmentType,
            movementPattern: movementPattern,
            isUnilateral: isUnilateral,
            defaultMetric: defaultMetric,
            defaultVbtMode: defaultVbtMode,
            vbtProfile: resolvedProfile,
            isCustom: true,
            notes: (trimmedNotes?.isEmpty == false) ? trimmedNotes : nil,
            createdAt: now,
            updatedAt: now
        )

        try await exerciseRepository.save(created)
        await loadExercises()
        return created
    }
}
