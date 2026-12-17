import Foundation
import Persistence
import Testing
import TrainingCore
@testable import GymApp

@MainActor
@Test func exerciseLibrarySearchesFiltersVBTAndCreatesCustomExercise() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let vm = ExerciseLibraryViewModel(
        exerciseRepository: container.exerciseRepository,
        ownerUserId: user.id
    )

    await vm.loadExercises()
    #expect(vm.exercises.count >= 120)

    // 1. Search filter ("Clean") returns Olympic cleans and hides Foam Roll.
    vm.searchText = "Clean"
    await vm.loadExercises()
    #expect(vm.exercises.contains { $0.name == "Hang Power Clean" })
    #expect(!vm.exercises.contains { $0.name == "Foam Roll" })

    // 2. VBT-only filter hides non-VBT mobility exercises.
    vm.searchText = ""
    vm.vbtOnly = true
    await vm.loadExercises()
    #expect(vm.exercises.contains { $0.name == "Hang Power Clean" })
    #expect(!vm.exercises.contains { $0.name == "Foam Roll" })

    // 3. Equipment filter (.kettlebell) shows kettlebell movements only.
    vm.vbtOnly = false
    vm.selectedEquipment = .kettlebell
    await vm.loadExercises()
    #expect(!vm.exercises.isEmpty)
    #expect(vm.exercises.allSatisfy { $0.equipmentType == .kettlebell })

    // 4. Create a custom exercise and verify it persists and reloads.
    vm.clearFilters()
    let created = try await vm.createCustomExercise(
        name: "Zercher Box Squat",
        category: .strength,
        equipmentType: .barbell,
        movementPattern: .squat,
        isUnilateral: false,
        defaultMetric: .reps,
        defaultVbtMode: .barbellPlate,
        vbtProfile: .standardStrength,
        notes: "Explosive drive off box"
    )
    #expect(created.isCustom)
    #expect(created.ownerUserId == user.id)
    #expect(vm.exercises.contains { $0.id == created.id })
}
