import Testing
@testable import GymApp

@MainActor
@Test func appContainerBootstrapsDefaultUserAndSeedsBundledExercises() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    #expect(container.isBootstrapped)
    #expect(container.bootstrapError == nil)
    #expect(container.currentUser != nil)

    let exercises = try await container.exerciseRepository.fetchAll(
        search: nil,
        category: nil,
        equipment: nil,
        vbtOnly: false
    )
    #expect(exercises.count >= 120)
}
