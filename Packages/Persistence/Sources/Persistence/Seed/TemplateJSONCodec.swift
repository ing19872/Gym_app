import Foundation
import TrainingCore

public enum TemplateImportError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(Int)
    case missingRequiredField(String)
    case invalidJSON(String)
    case bundledResourceMissing(String)
}

// MARK: - Versioned Transfer Schema (v1)

private struct CycleTemplateEnvelope: Codable, Sendable {
    let schemaVersion: Int
    let name: String
    let weeksCount: Int
    let daysPerWeek: Int
    let notes: String?
    let sessions: [SessionEnvelope]
}

private struct SessionEnvelope: Codable, Sendable {
    let weekNumber: Int?
    let dayNumber: Int?
    let title: String
    let notes: String?
    let blocks: [BlockEnvelope]
}

private struct BlockEnvelope: Codable, Sendable {
    let label: String
    let blockType: BlockType
    let notes: String?
    let exercises: [ExerciseRxEnvelope]
}

private struct ExerciseRxEnvelope: Codable, Sendable {
    let exerciseName: String
    let tempo: String?
    let cues: String?
    let restSeconds: Int?
    let sets: [SetRxEnvelope]
}

private struct SetRxEnvelope: Codable, Sendable {
    let setNumber: Int
    let setRole: SetRole
    let targetReps: Int?
    let repsScope: RepsScope
    let isAmrap: Bool?
    let targetDurationMinSec: Int?
    let targetDurationMaxSec: Int?
    let targetRpe: Double?
    let loadPrescriptionType: LoadPrescriptionType?
    let loadPercentage: Double?
    let loadHint: String?
}

public enum TemplateJSONCodec: Sendable {
    public static let currentSchemaVersion = 1

    public static func loadBundledGPPWeek1Data() throws -> Data {
        guard let url = Bundle.module.url(forResource: "sample_gpp_week1", withExtension: "json") else {
            throw TemplateImportError.bundledResourceMissing("sample_gpp_week1.json")
        }
        return try Data(contentsOf: url)
    }

    public static func exportCycle(_ fullCycle: FullCycleTemplate) throws -> Data {
        let sortedSessions = fullCycle.sessions.sorted { lhs, rhs in
            let lw = lhs.session.weekNumber ?? Int.max
            let rw = rhs.session.weekNumber ?? Int.max
            if lw != rw { return lw < rw }
            let ld = lhs.session.dayNumber ?? Int.max
            let rd = rhs.session.dayNumber ?? Int.max
            if ld != rd { return ld < rd }
            return lhs.session.title < rhs.session.title
        }
        let sessions = sortedSessions.map { fullSession in
            SessionEnvelope(
                weekNumber: fullSession.session.weekNumber,
                dayNumber: fullSession.session.dayNumber,
                title: fullSession.session.title,
                notes: fullSession.session.notes,
                blocks: fullSession.blocks.sorted(by: { $0.block.orderIndex < $1.block.orderIndex }).map { blockBundle in
                    BlockEnvelope(
                        label: blockBundle.block.label,
                        blockType: blockBundle.block.blockType,
                        notes: blockBundle.block.notes,
                        exercises: blockBundle.exercises.sorted(by: { $0.prescription.orderIndex < $1.prescription.orderIndex }).map { exBundle in
                            ExerciseRxEnvelope(
                                exerciseName: exBundle.exercise.name,
                                tempo: exBundle.prescription.tempo,
                                cues: exBundle.prescription.cues,
                                restSeconds: exBundle.prescription.restSeconds,
                                sets: exBundle.sets.sorted(by: { $0.setNumber < $1.setNumber }).map { setRx in
                                    SetRxEnvelope(
                                        setNumber: setRx.setNumber,
                                        setRole: setRx.setRole,
                                        targetReps: setRx.targetReps,
                                        repsScope: setRx.repsScope,
                                        isAmrap: setRx.isAmrap,
                                        targetDurationMinSec: setRx.targetDurationMinSec,
                                        targetDurationMaxSec: setRx.targetDurationMaxSec,
                                        targetRpe: setRx.targetRpe,
                                        loadPrescriptionType: setRx.loadPrescriptionType,
                                        loadPercentage: setRx.loadPercentage,
                                        loadHint: setRx.loadHint
                                    )
                                }
                            )
                        }
                    )
                }
            )
        }

        let envelope = CycleTemplateEnvelope(
            schemaVersion: currentSchemaVersion,
            name: fullCycle.cycle.name,
            weeksCount: fullCycle.cycle.weeksCount,
            daysPerWeek: fullCycle.cycle.daysPerWeek,
            notes: fullCycle.cycle.notes,
            sessions: sessions
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(envelope)
    }

    public static func importCycle(
        from data: Data,
        ownerUserId: UUID,
        exerciseRepo: any ExerciseRepository,
        programRepo: any ProgramRepository
    ) async throws -> CycleTemplate {
        // 1. Validate raw JSON & schema version before touching the database.
        let envelope: CycleTemplateEnvelope
        do {
            let versionProbe = try JSONDecoder().decode(SchemaVersionProbe.self, from: data)
            guard versionProbe.schemaVersion == currentSchemaVersion else {
                throw TemplateImportError.unsupportedSchemaVersion(versionProbe.schemaVersion)
            }
            envelope = try JSONDecoder().decode(CycleTemplateEnvelope.self, from: data)
        } catch let error as TemplateImportError {
            throw error
        } catch DecodingError.keyNotFound(let key, let context) {
            let path = (context.codingPath.map(\.stringValue) + [key.stringValue]).joined(separator: ".")
            throw TemplateImportError.missingRequiredField(path)
        } catch {
            throw TemplateImportError.invalidJSON(error.localizedDescription)
        }

        // 2. Validate required semantic fields up front so invalid payloads never trigger partial writes.
        guard !envelope.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TemplateImportError.missingRequiredField("name")
        }
        guard envelope.weeksCount > 0 else {
            throw TemplateImportError.missingRequiredField("weeksCount")
        }
        guard envelope.daysPerWeek > 0 else {
            throw TemplateImportError.missingRequiredField("daysPerWeek")
        }
        for sessionEnv in envelope.sessions {
            guard !sessionEnv.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw TemplateImportError.missingRequiredField("sessions[].title")
            }
            for blockEnv in sessionEnv.blocks {
                guard !blockEnv.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw TemplateImportError.missingRequiredField("blocks[].label")
                }
                for exEnv in blockEnv.exercises {
                    guard !exEnv.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw TemplateImportError.missingRequiredField("exercises[].exerciseName")
                    }
                }
            }
        }

        // 3. Resolve existing exercises case-insensitively and stage any new custom exercises in memory first.
        let now = Date()
        var resolvedExercises: [String: Exercise] = [:]
        var newCustomExercises: [Exercise] = []

        func resolveExercise(named rawName: String) async throws -> Exercise {
            let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.lowercased()
            if let cached = resolvedExercises[key] {
                return cached
            }
            if let existing = try await exerciseRepo.findByName(trimmed) {
                resolvedExercises[key] = existing
                return existing
            }
            let created = Exercise(
                ownerUserId: ownerUserId,
                name: trimmed,
                category: .strength,
                equipmentType: .other,
                movementPattern: .core,
                isCustom: true,
                createdAt: now,
                updatedAt: now
            )
            resolvedExercises[key] = created
            newCustomExercises.append(created)
            return created
        }

        // 4. Construct full domain hierarchy and persist atomically.
        let cycle = CycleTemplate(
            ownerUserId: ownerUserId,
            programId: nil,
            name: envelope.name.trimmingCharacters(in: .whitespacesAndNewlines),
            orderIndex: 0,
            weeksCount: envelope.weeksCount,
            daysPerWeek: envelope.daysPerWeek,
            notes: envelope.notes,
            createdAt: now,
            updatedAt: now
        )

        var fullSessions: [FullSessionTemplate] = []
        for sessionEnv in envelope.sessions {
            let session = SessionTemplate(
                ownerUserId: ownerUserId,
                cycleTemplateId: cycle.id,
                weekNumber: sessionEnv.weekNumber,
                dayNumber: sessionEnv.dayNumber,
                title: sessionEnv.title.trimmingCharacters(in: .whitespacesAndNewlines),
                notes: sessionEnv.notes,
                createdAt: now,
                updatedAt: now
            )

            var fullBlocks: [BlockWithExercises] = []
            for (blockIndex, blockEnv) in sessionEnv.blocks.enumerated() {
                let block = BlockTemplate(
                    sessionTemplateId: session.id,
                    label: blockEnv.label.trimmingCharacters(in: .whitespacesAndNewlines),
                    orderIndex: blockIndex,
                    blockType: blockEnv.blockType,
                    notes: blockEnv.notes,
                    createdAt: now,
                    updatedAt: now
                )

                var exBundles: [ExercisePrescriptionBundle] = []
                for (exIndex, exEnv) in blockEnv.exercises.enumerated() {
                    let exercise = try await resolveExercise(named: exEnv.exerciseName)
                    let rx = ExercisePrescription(
                        blockTemplateId: block.id,
                        exerciseId: exercise.id,
                        orderIndex: exIndex,
                        tempo: exEnv.tempo,
                        cues: exEnv.cues,
                        restSeconds: exEnv.restSeconds,
                        createdAt: now,
                        updatedAt: now
                    )
                    let sets = exEnv.sets.map { setEnv in
                        SetPrescription(
                            exercisePrescriptionId: rx.id,
                            setNumber: setEnv.setNumber,
                            setRole: setEnv.setRole,
                            targetReps: setEnv.targetReps,
                            repsScope: setEnv.repsScope,
                            isAmrap: setEnv.isAmrap ?? false,
                            targetDurationMinSec: setEnv.targetDurationMinSec,
                            targetDurationMaxSec: setEnv.targetDurationMaxSec,
                            targetRpe: setEnv.targetRpe,
                            loadPrescriptionType: setEnv.loadPrescriptionType ?? .manual,
                            loadPercentage: setEnv.loadPercentage,
                            loadHint: setEnv.loadHint,
                            createdAt: now,
                            updatedAt: now
                        )
                    }
                    exBundles.append(ExercisePrescriptionBundle(prescription: rx, exercise: exercise, sets: sets))
                }
                fullBlocks.append(BlockWithExercises(block: block, exercises: exBundles))
            }
            fullSessions.append(FullSessionTemplate(session: session, blocks: fullBlocks))
        }

        let bundle = FullCycleTemplate(cycle: cycle, sessions: fullSessions)
        if !newCustomExercises.isEmpty {
            try await exerciseRepo.saveAll(newCustomExercises)
        }
        try await programRepo.saveCycleTemplate(bundle)
        return cycle
    }
}

private struct SchemaVersionProbe: Decodable, Sendable {
    let schemaVersion: Int
}
