import Testing
@testable import TrainingCore

@Test func packageVersionIsDefined() {
    #expect(TrainingCoreMetadata.schemaVersion == 1)
}
