import Foundation
import Persistence
import Testing
import TrainingCore
@testable import GymApp

@MainActor
@Test func programsViewModelCreatesMultiWeekCycleDuplicatesWeekExportsAndStartsRun() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let vm = ProgramsViewModel(
        programRepository: container.programRepository,
        exerciseRepository: container.exerciseRepository,
        workoutRepository: container.workoutRepository,
        ownerUserId: user.id
    )

    // 1. Create a 3-week, 3-days/week cycle.
    var fullCycle = try await vm.createCycle(name: "Strength Block", weeksCount: 3, daysPerWeek: 3, notes: "Build to 2RM")
    #expect(fullCycle.cycle.weeksCount == 3)
    #expect(fullCycle.sessions.count == 3) // Week 1 Days 1-3 auto-created

    // 2. Add a lettered superset block E with mismatched set counts (8 Hang Power Clean + 7 2-DB Drop Box Jump)
    //    and a 2RM + 90% back-off set prescription.
    let clean = try #require(try await container.exerciseRepository.findByName("Hang Power Clean"))
    let jump = try #require(try await container.exerciseRepository.findByName("2-DB Drop Box Jump"))

    var day2 = try #require(fullCycle.sessions.first { $0.session.dayNumber == 2 })
    let blockE = BlockTemplate(sessionTemplateId: day2.session.id, label: "E", orderIndex: 0, blockType: .superset)
    let cleanRx = ExercisePrescription(blockTemplateId: blockE.id, exerciseId: clean.id, orderIndex: 0, tempo: nil, cues: "Explosive pull", restSeconds: 120)
    let jumpRx = ExercisePrescription(blockTemplateId: blockE.id, exerciseId: jump.id, orderIndex: 1, cues: "10-20 lb each")

    let cleanSets: [SetPrescription] = (1...8).map { n in
        if n == 6 {
            return SetPrescription(exercisePrescriptionId: cleanRx.id, setNumber: n, setRole: .topSetRM, targetReps: 2)
        } else if n >= 7 {
            return SetPrescription(
                exercisePrescriptionId: cleanRx.id,
                setNumber: n,
                setRole: .backoff,
                targetReps: 2,
                loadPrescriptionType: .percentTopSet,
                loadPercentage: 90.0,
                loadHint: "-10% from 2RM"
            )
        } else {
            return SetPrescription(exercisePrescriptionId: cleanRx.id, setNumber: n, setRole: .build, targetReps: 3)
        }
    }
    let jumpSets = (1...7).map { SetPrescription(exercisePrescriptionId: jumpRx.id, setNumber: $0, setRole: .working, targetReps: 1) }

    day2 = FullSessionTemplate(
        session: day2.session,
        blocks: [
            BlockWithExercises(
                block: blockE,
                exercises: [
                    ExercisePrescriptionBundle(prescription: cleanRx, exercise: clean, sets: cleanSets),
                    ExercisePrescriptionBundle(prescription: jumpRx, exercise: jump, sets: jumpSets)
                ]
            )
        ]
    )

    let updatedSessions = fullCycle.sessions.map { $0.session.id == day2.session.id ? day2 : $0 }
    fullCycle = FullCycleTemplate(cycle: fullCycle.cycle, sessions: updatedSessions)
    try await vm.saveCycle(fullCycle)

    // 3. Duplicate Week 1 -> Week 2 and verify Week 2 gets 3 cloned sessions.
    try await vm.duplicateWeek(cycleId: fullCycle.cycle.id, sourceWeek: 1, targetWeek: 2)
    let reloaded = try #require(try await vm.loadFullCycle(id: fullCycle.cycle.id))
    let week2 = reloaded.sessions.filter { $0.session.weekNumber == 2 }
    #expect(week2.count == 3)
    let week2Day2Block = week2.first { $0.session.dayNumber == 2 }?.blocks.first
    #expect(week2Day2Block?.exercises.first?.sets.count == 8)
    #expect(week2Day2Block?.exercises.last?.sets.count == 7)
    #expect(week2Day2Block?.exercises.first?.sets[6].loadPrescriptionType == .percentTopSet)

    // 4. Export JSON and re-import cleanly.
    let exported = try await vm.exportCycleJSON(cycleId: fullCycle.cycle.id)
    let reimported = try await vm.importCycleJSON(exported)
    #expect(reimported.name == "Strength Block")

    // 5. Start a CycleRun and verify monotonic runNumber == 1.
    let run1 = try await vm.startNewRun(cycleTemplateId: fullCycle.cycle.id)
    #expect(run1.runNumber == 1)
    #expect(vm.activeRuns.contains { $0.id == run1.id })

    // 6. Verify block relabelling helper.
    #expect(ProgramsViewModel.blockLabel(for: 0) == "A")
    #expect(ProgramsViewModel.blockLabel(for: 7) == "H")
    #expect(ProgramsViewModel.blockLabel(for: 26) == "AA")
}
