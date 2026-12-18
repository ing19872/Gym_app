import Foundation
import Testing
@testable import TrainingCore

@Test func mobilityTimerShowsOnlyTimerAndNoWeightRepsOrRPE() {
    let foamRoll = Exercise(
        name: "Foam Roll",
        category: .mobility,
        equipmentType: .other,
        movementPattern: .mobility,
        defaultMetric: .duration
    )
    let set = LoggedSet(workoutSessionId: UUID(), exerciseId: foamRoll.id, blockLabel: "A", exerciseOrder: 0, setNumber: 1, setRole: .warmup)
    let rx = SetPrescription(exercisePrescriptionId: UUID(), setNumber: 1, setRole: .warmup, targetDurationMinSec: 300)

    let profile = ExerciseRecordingProfile.resolve(exercise: foamRoll, set: set, prescription: rx)
    #expect(profile.showsDurationTimer == true)
    #expect(profile.showsDurationInput == false)
    #expect(profile.showsWeight == false)
    #expect(profile.showsReps == false)
    #expect(profile.showsRPE == false)
    #expect(profile.showsHeight == false)
}

@Test func isometricHoldShowsTimerAndDurationInputOnly() {
    let hollow = Exercise(
        name: "Hollow Hold",
        category: .isometric,
        equipmentType: .bodyweight,
        movementPattern: .core,
        defaultMetric: .duration
    )
    let set = LoggedSet(workoutSessionId: UUID(), exerciseId: hollow.id, blockLabel: "D", exerciseOrder: 2, setNumber: 1)
    let rx = SetPrescription(exercisePrescriptionId: UUID(), setNumber: 1, targetDurationMinSec: 20)

    let profile = ExerciseRecordingProfile.resolve(exercise: hollow, set: set, prescription: rx)
    #expect(profile.showsDurationTimer == true)
    #expect(profile.showsDurationInput == true)
    #expect(profile.showsWeight == false)
    #expect(profile.showsReps == false)
    #expect(profile.showsRPE == false)
}

@Test func loadedCarryShowsWeightTimerAndDuration() {
    let carry = Exercise(
        name: "DB Farmer's Carry",
        category: .conditioning,
        equipmentType: .dumbbellPair,
        movementPattern: .carry,
        defaultMetric: .duration
    )
    let set = LoggedSet(workoutSessionId: UUID(), exerciseId: carry.id, blockLabel: "A", exerciseOrder: 0, setNumber: 1, isPerHand: true)

    let profile = ExerciseRecordingProfile.resolve(exercise: carry, set: set, prescription: nil)
    #expect(profile.showsWeight == true)
    #expect(profile.showsDurationTimer == true)
    #expect(profile.showsDurationInput == true)
    #expect(profile.showsReps == false)
}

@Test func bodyweightAndBandRepsHideWeightUnlessChoiceWeightOrLogged() {
    let chinUp = Exercise(
        name: "Eccentric-Accentuated Chin-up",
        category: .strength,
        equipmentType: .bodyweight,
        movementPattern: .pullVertical,
        defaultMetric: .reps
    )
    let set1BW = LoggedSet(workoutSessionId: UUID(), exerciseId: chinUp.id, blockLabel: "D", exerciseOrder: 0, setNumber: 1, setRole: .bwOnly)
    let rx1BW = SetPrescription(exercisePrescriptionId: UUID(), setNumber: 1, setRole: .bwOnly, targetReps: 3, loadHint: "BW only")
    let profile1 = ExerciseRecordingProfile.resolve(exercise: chinUp, set: set1BW, prescription: rx1BW)
    #expect(profile1.showsWeight == false)
    #expect(profile1.showsReps == true)

    let set2Choice = LoggedSet(workoutSessionId: UUID(), exerciseId: chinUp.id, blockLabel: "D", exerciseOrder: 0, setNumber: 2, setRole: .working)
    let rx2Choice = SetPrescription(exercisePrescriptionId: UUID(), setNumber: 2, setRole: .working, targetReps: 3, loadHint: "Choice weight")
    let profile2 = ExerciseRecordingProfile.resolve(exercise: chinUp, set: set2Choice, prescription: rx2Choice)
    #expect(profile2.showsWeight == true)
    #expect(profile2.showsReps == true)

    let bandPullApart = Exercise(
        name: "Full ROM Band Pull-Apart",
        category: .strength,
        equipmentType: .band,
        movementPattern: .pullHorizontal,
        defaultMetric: .reps
    )
    let bandSet = LoggedSet(workoutSessionId: UUID(), exerciseId: bandPullApart.id, blockLabel: "F", exerciseOrder: 1, setNumber: 1)
    let bandProfile = ExerciseRecordingProfile.resolve(exercise: bandPullApart, set: bandSet, prescription: nil)
    #expect(bandProfile.showsWeight == false)
    #expect(bandProfile.showsReps == true)
    #expect(bandProfile.showsRPE == false)
}

@Test func loadedStrengthAndBoxJumpShowExpectedInputs() {
    let clean = Exercise(
        name: "Hang Power Clean",
        category: .power,
        equipmentType: .barbell,
        movementPattern: .olympic,
        defaultMetric: .reps
    )
    let cleanSet = LoggedSet(workoutSessionId: UUID(), exerciseId: clean.id, blockLabel: "E", exerciseOrder: 0, setNumber: 7, setRole: .hard)
    let cleanRx = SetPrescription(exercisePrescriptionId: UUID(), setNumber: 7, setRole: .hard, targetReps: 3, targetRpe: 8.0)
    let cleanProfile = ExerciseRecordingProfile.resolve(exercise: clean, set: cleanSet, prescription: cleanRx)
    #expect(cleanProfile.showsWeight == true)
    #expect(cleanProfile.showsReps == true)
    #expect(cleanProfile.showsRPE == true)
    #expect(cleanProfile.showsHeight == false)

    let boxJump = Exercise(
        name: "2-DB Drop Box Jump",
        category: .plyometric,
        equipmentType: .dumbbellPair,
        movementPattern: .jump,
        defaultMetric: .reps
    )
    let jumpSet = LoggedSet(workoutSessionId: UUID(), exerciseId: boxJump.id, blockLabel: "E", exerciseOrder: 1, setNumber: 1, isPerHand: true)
    let jumpProfile = ExerciseRecordingProfile.resolve(exercise: boxJump, set: jumpSet, prescription: nil)
    #expect(jumpProfile.showsWeight == true)
    #expect(jumpProfile.showsReps == true)
    #expect(jumpProfile.showsHeight == true)
    #expect(jumpProfile.showsRPE == false)
}

@Test func cardioErgMachineHidesWeightAndShowsTimer() {
    let rower = Exercise(
        name: "Rowing Ergometer",
        category: .conditioning,
        equipmentType: .machine,
        movementPattern: .pullHorizontal,
        defaultMetric: .duration
    )
    let set = LoggedSet(workoutSessionId: UUID(), exerciseId: rower.id, blockLabel: "A", exerciseOrder: 0, setNumber: 1)
    let profile = ExerciseRecordingProfile.resolve(exercise: rower, set: set, prescription: nil)
    #expect(profile.showsWeight == false)
    #expect(profile.showsDurationTimer == true)
    #expect(profile.showsDurationInput == true)
}

@Test func supportsBoxHeightOnlyForBoxExercisesAndLoggedHeights() {
    let boxJump = Exercise(name: "2-DB Drop Box Jump", category: .plyometric, equipmentType: .dumbbellPair, movementPattern: .jump)
    let boxSquat = Exercise(name: "Barbell Box Squat", category: .strength, equipmentType: .barbell, movementPattern: .squat)
    let pistolBox = Exercise(name: "Pistol Squat off Box", category: .strength, equipmentType: .bodyweight, movementPattern: .squat)
    let backSquat = Exercise(name: "Barbell Back Squat", category: .strength, equipmentType: .barbell, movementPattern: .squat)
    let shinBox = Exercise(name: "Hand-Supported Shin Box Switch", category: .mobility, equipmentType: .bodyweight, movementPattern: .mobility, defaultMetric: .duration)
    let clean = Exercise(name: "Hang Power Clean", category: .power, equipmentType: .barbell, movementPattern: .olympic)

    #expect(ExerciseRecordingProfile.supportsBoxHeight(exercise: boxJump) == true)
    #expect(ExerciseRecordingProfile.supportsBoxHeight(exercise: boxSquat) == true)
    #expect(ExerciseRecordingProfile.supportsBoxHeight(exercise: pistolBox) == true)
    #expect(ExerciseRecordingProfile.supportsBoxHeight(exercise: backSquat) == false)
    #expect(ExerciseRecordingProfile.supportsBoxHeight(exercise: shinBox) == false)
    #expect(ExerciseRecordingProfile.supportsBoxHeight(exercise: clean) == false)

    let historicalSetWithHeight = LoggedSet(
        workoutSessionId: UUID(),
        exerciseId: backSquat.id,
        blockLabel: "A",
        exerciseOrder: 0,
        setNumber: 1,
        heightValue: 18,
        heightUnit: .inches
    )
    #expect(ExerciseRecordingProfile.supportsBoxHeight(exercise: backSquat, set: historicalSetWithHeight) == true)
}
