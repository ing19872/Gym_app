import Foundation
import Testing
import TrainingCore
@testable import Persistence

@Test func seederLoadsBundledExercisesIdempotentlyAndTagsVBTProfiles() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)

    let firstCount = try await ExerciseSeeder.seedBundledExercisesIfNeeded(into: exerciseRepo)
    let secondCount = try await ExerciseSeeder.seedBundledExercisesIfNeeded(into: exerciseRepo)

    #expect(firstCount >= 120)
    #expect(secondCount == 0)

    let clean = try await exerciseRepo.findByName("Hang Power Clean")
    #expect(clean?.vbtProfile == .olympicPull)
    #expect(clean?.defaultVbtMode == .barbellPlate)

    let foamRoll = try #require(try await exerciseRepo.findByName("Foam Roll"))
    #expect(foamRoll.defaultVbtMode == VBTMode.none)
    #expect(foamRoll.vbtProfile == VBTProfile.none)

    let splitSquat = try await exerciseRepo.findByName("Barbell Bulgarian Split Squat")
    #expect(splitSquat?.isUnilateral == true)
    #expect(splitSquat?.vbtProfile == .standardStrength)

    let kbSwing = try await exerciseRepo.findByName("Kettlebell Swing")
    #expect(kbSwing?.equipmentType == .kettlebell)

    let suspensionRow = try await exerciseRepo.findByName("Suspension Row")
    #expect(suspensionRow?.equipmentType == .suspension)
}

@Test func importsSampleGPPWeek1WithoutDuplicatingBundledExercises() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let programRepo = SQLiteProgramRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()
    _ = try await ExerciseSeeder.seedBundledExercisesIfNeeded(into: exerciseRepo)
    let beforeCount = try await exerciseRepo.fetchAll().count

    let data = try TemplateJSONCodec.loadBundledGPPWeek1Data()
    let cycle = try await TemplateJSONCodec.importCycle(
        from: data,
        ownerUserId: user.id,
        exerciseRepo: exerciseRepo,
        programRepo: programRepo
    )

    let afterCount = try await exerciseRepo.fetchAll().count
    #expect(cycle.name == "GPP — General Preparation Phase")
    #expect(cycle.daysPerWeek == 3)
    #expect(afterCount == beforeCount)

    let full = try await programRepo.fetchFullCycleTemplate(id: cycle.id)
    #expect(full?.sessions.count == 3)

    // Day 2 Block E must have 8 sets Hang Power Clean + 7 sets 2-DB Drop Box Jump.
    let day2 = full?.sessions.first { $0.session.dayNumber == 2 }
    let blockE = day2?.blocks.first { $0.block.label == "E" }
    #expect(blockE?.block.blockType == .superset)
    #expect(blockE?.exercises.count == 2)
    #expect(blockE?.exercises.first?.sets.count == 8)
    #expect(blockE?.exercises.last?.sets.count == 7)
}

@Test func exportsAndReimportsCycleTemplateFaithfully() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let programRepo = SQLiteProgramRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()
    _ = try await ExerciseSeeder.seedBundledExercisesIfNeeded(into: exerciseRepo)

    let data = try TemplateJSONCodec.loadBundledGPPWeek1Data()
    let imported = try await TemplateJSONCodec.importCycle(
        from: data,
        ownerUserId: user.id,
        exerciseRepo: exerciseRepo,
        programRepo: programRepo
    )
    let full = try #require(try await programRepo.fetchFullCycleTemplate(id: imported.id))

    let exportedData = try TemplateJSONCodec.exportCycle(full)
    let reimported = try await TemplateJSONCodec.importCycle(
        from: exportedData,
        ownerUserId: user.id,
        exerciseRepo: exerciseRepo,
        programRepo: programRepo
    )
    let fullReimported = try #require(try await programRepo.fetchFullCycleTemplate(id: reimported.id))
    #expect(fullReimported.sessions.count == full.sessions.count)
    #expect(fullReimported.sessions.map(\.blocks.count) == full.sessions.map(\.blocks.count))

    // Deep field verification on Day 2 Block E (Hang Power Clean RPE ramp + 2-DB Drop Box Jump) and Day 1 Block D (tempo).
    let day1BlockD = fullReimported.sessions.first { $0.session.dayNumber == 1 }?.blocks.first { $0.block.label == "D" }
    #expect(day1BlockD?.exercises.first?.prescription.tempo == "5-3-X-0")
    #expect(day1BlockD?.exercises.first?.prescription.restSeconds == 120)

    let day2BlockE = fullReimported.sessions.first { $0.session.dayNumber == 2 }?.blocks.first { $0.block.label == "E" }
    let cleanSets = day2BlockE?.exercises.first?.sets ?? []
    #expect(cleanSets.count == 8)
    #expect(cleanSets[0].setRole == .barOnly)
    #expect(cleanSets[6].targetRpe == 8.0)
    #expect(cleanSets[6].setRole == .hard)
}

@Test func deduplicatesCaseInsensitiveBundledAndCustomExercisesOnImport() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let programRepo = SQLiteProgramRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()
    _ = try await ExerciseSeeder.seedBundledExercisesIfNeeded(into: exerciseRepo)
    let beforeCount = try await exerciseRepo.fetchAll().count

    let customJSON = Data("""
    {
      "schemaVersion": 1,
      "name": "Backoff & Custom Test",
      "weeksCount": 1,
      "daysPerWeek": 1,
      "sessions": [
        {
          "weekNumber": 1,
          "dayNumber": 1,
          "title": "Day 1",
          "blocks": [
            {
              "label": "A",
              "blockType": "superset",
              "exercises": [
                {
                  "exerciseName": "hang power clean",
                  "sets": [
                    { "setNumber": 1, "setRole": "top_set_rm", "targetReps": 2, "repsScope": "total" },
                    { "setNumber": 2, "setRole": "backoff", "targetReps": 2, "repsScope": "total", "loadPrescriptionType": "percent_top_set", "loadPercentage": 90.0 }
                  ]
                },
                {
                  "exerciseName": "Custom Sled March",
                  "sets": [
                    { "setNumber": 1, "setRole": "working", "targetReps": 10, "repsScope": "total", "isAmrap": true }
                  ]
                },
                {
                  "exerciseName": "custom sled march",
                  "sets": [
                    { "setNumber": 1, "setRole": "working", "targetReps": 10, "repsScope": "total" }
                  ]
                }
              ]
            }
          ]
        }
      ]
    }
    """.utf8)

    let cycle = try await TemplateJSONCodec.importCycle(
        from: customJSON,
        ownerUserId: user.id,
        exerciseRepo: exerciseRepo,
        programRepo: programRepo
    )
    let afterCount = try await exerciseRepo.fetchAll().count
    // Only 1 new custom exercise ("Custom Sled March") should be added; "hang power clean" and "custom sled march" reuse existing rows.
    #expect(afterCount == beforeCount + 1)

    let full = try #require(try await programRepo.fetchFullCycleTemplate(id: cycle.id))
    let cleanRx = full.sessions.first?.blocks.first?.exercises.first
    #expect(cleanRx?.sets[1].loadPrescriptionType == .percentTopSet)
    #expect(cleanRx?.sets[1].loadPercentage == 90.0)
    #expect(full.sessions.first?.blocks.first?.exercises[1].sets.first?.isAmrap == true)
}

@Test func rejectsUnsupportedSchemaVersionAndMalformedJSONWithoutPartialWrites() async throws {
    let appDB = try AppDatabase.makeEmptyInMemory()
    let userRepo = SQLiteUserRepository(database: appDB)
    let exerciseRepo = SQLiteExerciseRepository(database: appDB)
    let programRepo = SQLiteProgramRepository(database: appDB)

    let user = try await userRepo.fetchDefaultUser()

    let badVersion = Data(#"{"schemaVersion": 99, "name": "Bad", "weeksCount": 3, "daysPerWeek": 3, "sessions": []}"#.utf8)
    await #expect(throws: TemplateImportError.unsupportedSchemaVersion(99)) {
        _ = try await TemplateJSONCodec.importCycle(
            from: badVersion,
            ownerUserId: user.id,
            exerciseRepo: exerciseRepo,
            programRepo: programRepo
        )
    }

    let omittedNameKey = Data(#"{"schemaVersion": 1, "weeksCount": 3, "daysPerWeek": 3, "sessions": []}"#.utf8)
    await #expect(throws: TemplateImportError.missingRequiredField("name")) {
        _ = try await TemplateJSONCodec.importCycle(
            from: omittedNameKey,
            ownerUserId: user.id,
            exerciseRepo: exerciseRepo,
            programRepo: programRepo
        )
    }

    let missingName = Data(#"{"schemaVersion": 1, "name": "   ", "weeksCount": 3, "daysPerWeek": 3, "sessions": []}"#.utf8)
    await #expect(throws: TemplateImportError.missingRequiredField("name")) {
        _ = try await TemplateJSONCodec.importCycle(
            from: missingName,
            ownerUserId: user.id,
            exerciseRepo: exerciseRepo,
            programRepo: programRepo
        )
    }

    let brokenJSON = Data(#"{ not valid json"#.utf8)
    do {
        _ = try await TemplateJSONCodec.importCycle(
            from: brokenJSON,
            ownerUserId: user.id,
            exerciseRepo: exerciseRepo,
            programRepo: programRepo
        )
        Issue.record("Expected invalidJSON error")
    } catch let error as TemplateImportError {
        if case .invalidJSON = error {
            // Expected
        } else {
            Issue.record("Unexpected TemplateImportError: \(error)")
        }
    }

    let cycles = try await programRepo.fetchCycleTemplates()
    #expect(cycles.isEmpty)
}
