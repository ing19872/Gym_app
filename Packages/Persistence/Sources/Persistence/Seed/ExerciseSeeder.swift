import Foundation
import TrainingCore

public enum ExerciseSeedError: Error, Equatable, Sendable {
    case bundledResourceMissing(String)
}

private struct SeedExerciseEntry: Decodable, Sendable {
    let name: String
    let category: ExerciseCategory
    let equipmentType: EquipmentType
    let movementPattern: MovementPattern
    let isUnilateral: Bool
    let defaultMetric: MetricType
    let defaultVbtMode: VBTMode
    let vbtProfile: VBTProfile
    let notes: String?

    enum CodingKeys: String, CodingKey {
        case name
        case category
        case equipmentType = "equipment_type"
        case movementPattern = "movement_pattern"
        case isUnilateral = "is_unilateral"
        case defaultMetric = "default_metric"
        case defaultVbtMode = "default_vbt_mode"
        case vbtProfile = "vbt_profile"
        case notes
    }
}

public enum ExerciseSeeder: Sendable {
    /// Seeds all bundled S&C exercises that do not yet exist in `repo` (matched case-insensitively by name).
    /// Returns the number of newly inserted exercises.
    public static func seedBundledExercisesIfNeeded(into repo: any ExerciseRepository) async throws -> Int {
        guard let url = Bundle.module.url(forResource: "seed_exercises", withExtension: "json") else {
            throw ExerciseSeedError.bundledResourceMissing("seed_exercises.json")
        }
        let data = try Data(contentsOf: url)
        let entries = try JSONDecoder().decode([SeedExerciseEntry].self, from: data)

        let existing = try await repo.fetchAll(search: nil, category: nil, equipment: nil, vbtOnly: false)
        var existingNames = Set(existing.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })

        let now = Date()
        var toInsert: [Exercise] = []
        for entry in entries {
            let trimmedName = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmedName.lowercased()
            guard !existingNames.contains(key) else { continue }

            let exercise = Exercise(
                ownerUserId: nil,
                name: trimmedName,
                category: entry.category,
                equipmentType: entry.equipmentType,
                movementPattern: entry.movementPattern,
                isUnilateral: entry.isUnilateral,
                defaultMetric: entry.defaultMetric,
                defaultVbtMode: entry.defaultVbtMode,
                vbtProfile: entry.vbtProfile,
                isCustom: false,
                notes: entry.notes,
                createdAt: now,
                updatedAt: now
            )
            toInsert.append(exercise)
            existingNames.insert(key)
        }
        try await repo.saveAll(toInsert)
        return toInsert.count
    }
}
