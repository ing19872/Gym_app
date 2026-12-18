import Foundation
import Persistence
import Testing
import TrainingCore
import VBTCamera
import VBTMath
@testable import GymApp

@MainActor
@Test func togglingRepExcludedUpdatesMetricsAndPersists() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let squat = try #require(try await container.exerciseRepository.findByName("Barbell Back Squat"))
    let sessionDetail = try await container.workoutRepository.startWorkoutSession(
        from: nil,
        cycleRunId: nil,
        ownerUserId: user.id,
        performedAt: Date(),
        defaultUnit: .lb
    )
    let loggedSet = LoggedSet(
        workoutSessionId: sessionDetail.session.id,
        exerciseId: squat.id,
        blockLabel: "A",
        exerciseOrder: 0,
        setNumber: 1
    )
    try await container.workoutRepository.saveLoggedSet(loggedSet)

    let recordingId = UUID()
    let recording = VBTSetRecording(
        id: recordingId,
        loggedSetId: loggedSet.id,
        trackingMode: .barbellPlate,
        vbtProfile: .standardStrength,
        calibrationMethod: .plateDiameter,
        calibrationValueMm: 450,
        fps: 60,
        meanVelocityMps: 0.703,
        peakVelocityMps: 1.25,
        velocityLossPct: 55.56,
        meanRomCm: 48.67,
        deviceModel: "iPhone 17"
    )
    let reps = [
        VBTRep(vbtSetRecordingId: recordingId, repNumber: 1, startTimestampSec: 0.0, peakTimestampSec: 0.2, endTimestampSec: 0.5, meanVelocityMps: 0.40, peakVelocityMps: 0.55, romCm: 18, concentricDurationMs: 500, eccentricDurationMs: 0),
        VBTRep(vbtSetRecordingId: recordingId, repNumber: 2, startTimestampSec: 2.0, peakTimestampSec: 2.3, endTimestampSec: 2.7, meanVelocityMps: 0.90, peakVelocityMps: 1.25, romCm: 65, concentricDurationMs: 700, eccentricDurationMs: 1000),
        VBTRep(vbtSetRecordingId: recordingId, repNumber: 3, startTimestampSec: 4.0, peakTimestampSec: 4.4, endTimestampSec: 4.9, meanVelocityMps: 0.81, peakVelocityMps: 1.15, romCm: 63, concentricDurationMs: 900, eccentricDurationMs: 1100)
    ]
    try await container.vbtRecordingRepository.saveRecording(recording, reps: reps)

    let vm = PostSetVBTReviewViewModel(
        recording: recording,
        reps: reps,
        vbtRecordingRepository: container.vbtRecordingRepository,
        clipStorageManager: container.clipStorageManager
    )

    await vm.toggleRepExcluded(repId: reps[0].id)

    #expect(vm.reps.first(where: { $0.id == reps[0].id })?.isExcluded == true)
    #expect(abs((vm.recording.meanVelocityMps ?? 0) - 0.855) < 0.01)
    #expect(abs((vm.recording.velocityLossPct ?? 0) - 10.0) < 0.2)

    let persisted = try await container.vbtRecordingRepository.fetchRecordings(for: loggedSet.id)
    #expect(abs((persisted.first?.recording.meanVelocityMps ?? 0) - 0.855) < 0.01)
}

@MainActor
@Test func recalibratingPlateDiameterOnPrunedClipReloadsTrajectoryAndRecomputesReps() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let squat = try #require(try await container.exerciseRepository.findByName("Barbell Back Squat"))
    let sessionDetail = try await container.workoutRepository.startWorkoutSession(
        from: nil,
        cycleRunId: nil,
        ownerUserId: user.id,
        performedAt: Date(),
        defaultUnit: .lb
    )
    let loggedSet = LoggedSet(
        workoutSessionId: sessionDetail.session.id,
        exerciseId: squat.id,
        blockLabel: "A",
        exerciseOrder: 0,
        setNumber: 1
    )
    try await container.workoutRepository.saveLoggedSet(loggedSet)

    // Synthesize 2 squats in pixel space assuming 0.002 m/px (e.g. 450 mm plate = 225 px).
    let fps = 60.0
    let frameHeightPx = 1920.0
    let initialMpp = 0.002
    var raw: [RawTrackSample] = []
    var t = 0.0
    func appendMove(from y0: Double, to y1: Double, duration: Double) {
        let steps = Int(duration * fps)
        for i in 1...steps {
            let phase = Double(i) / Double(steps)
            let yM = y0 + (y1 - y0) * 0.5 * (1.0 - cos(.pi * phase))
            let yPx = frameHeightPx - (yM / initialMpp)
            raw.append(RawTrackSample(timestampSec: t, xPx: 540, yPx: yPx, confidence: 0.95))
            t += 1.0 / fps
        }
    }
    appendMove(from: 1.40, to: 1.40, duration: 0.25)
    for _ in 0..<2 {
        appendMove(from: 1.40, to: 0.75, duration: 0.90)
        appendMove(from: 0.75, to: 1.40, duration: 0.65)
        appendMove(from: 1.40, to: 1.40, duration: 0.30)
    }

    let recordingId = UUID()
    let trajPath = try container.clipStorageManager.saveTrajectory(raw, recordingId: recordingId)
    let initialRefined = OfflineVideoRefiner.refineSamples(
        rawSamples: raw,
        metersPerPixel: initialMpp,
        frameHeightPx: frameHeightPx,
        profile: .standardStrength,
        smoothingWindow: 9
    )

    // Simulate pruned clip (videoLocalPath == nil, videoPrunedAt != nil).
    let recording = VBTSetRecording(
        id: recordingId,
        loggedSetId: loggedSet.id,
        trackingMode: .barbellPlate,
        vbtProfile: .standardStrength,
        calibrationMethod: .plateDiameter,
        calibrationValueMm: 450.0,
        fps: 60,
        videoLocalPath: nil,
        videoPrunedAt: Date(),
        rawTrajectoryPath: trajPath,
        meanVelocityMps: initialRefined.summary?.meanVelocityMps,
        peakVelocityMps: initialRefined.summary?.peakVelocityMps,
        velocityLossPct: initialRefined.summary?.velocityLossPct,
        meanRomCm: initialRefined.summary?.meanRomCm,
        deviceModel: "iPhone 11"
    )
    let initialReps = initialRefined.reps.map { rep in
        VBTRep(
            vbtSetRecordingId: recordingId,
            repNumber: rep.repNumber,
            startTimestampSec: rep.startTimestampSec,
            peakTimestampSec: rep.peakTimestampSec,
            endTimestampSec: rep.endTimestampSec,
            meanVelocityMps: rep.meanVelocityMps,
            peakVelocityMps: rep.peakVelocityMps,
            romCm: rep.romCm,
            concentricDurationMs: rep.concentricDurationMs,
            eccentricDurationMs: rep.eccentricDurationMs,
            barPath: rep.barPath.map { BarPathPoint(xMeters: $0.xMeters, yMeters: $0.yMeters) }
        )
    }
    try await container.vbtRecordingRepository.saveRecording(recording, reps: initialReps)

    let vm = PostSetVBTReviewViewModel(
        recording: recording,
        reps: initialReps,
        vbtRecordingRepository: container.vbtRecordingRepository,
        clipStorageManager: container.clipStorageManager
    )

    // Recalibrate from 450 mm to 350 mm plate without video!
    await vm.recalibratePlateDiameter(newDiameterMm: 350.0, frameHeightPx: frameHeightPx)

    #expect(vm.recording.calibrationValueMm == 350.0)
    #expect(vm.reps.count == 2)
    let expectedScale = 350.0 / 450.0
    let oldMean = try #require(initialRefined.summary?.meanVelocityMps)
    let newMean = try #require(vm.recording.meanVelocityMps)
    #expect(abs(newMean - oldMean * expectedScale) < 0.03)

    let persisted = try await container.vbtRecordingRepository.fetchRecordings(for: loggedSet.id)
    #expect(persisted.first?.recording.calibrationValueMm == 350.0)
    #expect(persisted.first?.reps.count == 2)
}

@MainActor
@Test func togglingKeepVideoForeverPersists() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let squat = try #require(try await container.exerciseRepository.findByName("Barbell Back Squat"))
    let sessionDetail = try await container.workoutRepository.startWorkoutSession(
        from: nil,
        cycleRunId: nil,
        ownerUserId: user.id,
        performedAt: Date(),
        defaultUnit: .lb
    )
    let loggedSet = LoggedSet(workoutSessionId: sessionDetail.session.id, exerciseId: squat.id, blockLabel: "A", exerciseOrder: 0, setNumber: 1)
    try await container.workoutRepository.saveLoggedSet(loggedSet)

    let recording = VBTSetRecording(
        loggedSetId: loggedSet.id,
        trackingMode: .barbellPlate,
        vbtProfile: .standardStrength,
        calibrationMethod: .plateDiameter,
        keepVideoForever: false,
        deviceModel: "iPhone 17"
    )
    try await container.vbtRecordingRepository.saveRecording(recording, reps: [])

    let vm = PostSetVBTReviewViewModel(
        recording: recording,
        reps: [],
        vbtRecordingRepository: container.vbtRecordingRepository,
        clipStorageManager: container.clipStorageManager
    )

    await vm.toggleKeepVideoForever()

    #expect(vm.recording.keepVideoForever == true)
    let persisted = try await container.vbtRecordingRepository.fetchRecordings(for: loggedSet.id)
    #expect(persisted.first?.recording.keepVideoForever == true)
}

@MainActor
@Test func recordJumpRepComputesJumpHeightMathAndPersistsToSQLite() async throws {
    let container = try AppContainer.makeInMemory()
    await container.bootstrap()

    let user = try #require(container.currentUser)
    let pogo = try #require(try await container.exerciseRepository.findByName("Deep Squat Pogos"))
    let sessionDetail = try await container.workoutRepository.startWorkoutSession(
        from: nil,
        cycleRunId: nil,
        ownerUserId: user.id,
        performedAt: Date(),
        defaultUnit: .lb
    )
    let loggedSet = LoggedSet(workoutSessionId: sessionDetail.session.id, exerciseId: pogo.id, blockLabel: "D", exerciseOrder: 0, setNumber: 1)
    try await container.workoutRepository.saveLoggedSet(loggedSet)

    let recording = VBTSetRecording(
        loggedSetId: loggedSet.id,
        trackingMode: .coremlObject,
        vbtProfile: .jump,
        calibrationMethod: .referenceLength,
        deviceModel: "iPad Pro"
    )
    try await container.vbtRecordingRepository.saveRecording(recording, reps: [])

    let vm = PostSetVBTReviewViewModel(
        recording: recording,
        reps: [],
        vbtRecordingRepository: container.vbtRecordingRepository,
        clipStorageManager: container.clipStorageManager
    )
    #expect(vm.trackingMode == .jumpHeight)

    // Touchdown at 1.00s, takeoff at 1.25s (GCT = 250ms), landing at 1.85s (flight = 600ms).
    await vm.recordJumpRep(takeoffSec: 1.25, landingSec: 1.85, touchdownSec: 1.00)

    #expect(vm.reps.count == 1)
    let rep = try #require(vm.reps.first)
    #expect(abs((rep.flightTimeMs ?? 0) - 600.0) < 0.01)
    #expect(abs((rep.groundContactTimeMs ?? 0) - 250.0) < 0.01)
    let expectedHeightCm = JumpHeightMath.jumpHeightCm(flightTimeSeconds: 0.60)
    #expect(abs((rep.jumpHeightCm ?? 0) - expectedHeightCm) < 0.01)

    let derived = try #require(vm.jumpMetrics(for: rep))
    #expect(abs(derived.takeoffVelocityMps - JumpHeightMath.takeoffVelocityMps(flightTimeSeconds: 0.60)) < 0.001)
    #expect(derived.reactiveStrengthIndex != nil)

    let persisted = try await container.vbtRecordingRepository.fetchRecordings(for: loggedSet.id)
    let storedRep = try #require(persisted.first?.reps.first)
    #expect(abs((storedRep.flightTimeMs ?? 0) - 600.0) < 0.01)
    #expect(abs((storedRep.jumpHeightCm ?? 0) - expectedHeightCm) < 0.01)
    #expect(abs((storedRep.groundContactTimeMs ?? 0) - 250.0) < 0.01)
}
