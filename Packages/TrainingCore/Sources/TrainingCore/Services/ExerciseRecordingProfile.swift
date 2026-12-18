import Foundation

/// Determines which logging inputs should appear on a set row for a given exercise and prescription.
public struct ExerciseRecordingProfile: Equatable, Hashable, Sendable {
    public let showsWeight: Bool
    public let showsReps: Bool
    public let showsDurationTimer: Bool
    public let showsDurationInput: Bool
    public let showsRPE: Bool
    public let showsHeight: Bool

    public init(
        showsWeight: Bool,
        showsReps: Bool,
        showsDurationTimer: Bool,
        showsDurationInput: Bool,
        showsRPE: Bool,
        showsHeight: Bool
    ) {
        self.showsWeight = showsWeight
        self.showsReps = showsReps
        self.showsDurationTimer = showsDurationTimer
        self.showsDurationInput = showsDurationInput
        self.showsRPE = showsRPE
        self.showsHeight = showsHeight
    }

    public static func resolve(
        exercise: Exercise,
        set: LoggedSet,
        prescription: SetPrescription?
    ) -> ExerciseRecordingProfile {
        let isTimed = exercise.defaultMetric == .duration || prescription?.targetDurationMinSec != nil
        let showsDurationTimer = isTimed
        let showsDurationInput = isTimed && exercise.category != .mobility
        let showsReps = !isTimed

        let showsWeight = resolveShowsWeight(exercise: exercise, set: set, prescription: prescription)

        let showsRPE: Bool = {
            if prescription?.targetRpe != nil || set.rpeActual != nil {
                return true
            }
            if set.setRole == .warmup || set.setRole == .barOnly {
                return false
            }
            if exercise.equipmentType == .band {
                return false
            }
            return exercise.category == .strength || exercise.category == .power
        }()

        let showsHeight = set.heightValue != nil
            || exercise.name.localizedCaseInsensitiveContains("box jump")

        return ExerciseRecordingProfile(
            showsWeight: showsWeight,
            showsReps: showsReps,
            showsDurationTimer: showsDurationTimer,
            showsDurationInput: showsDurationInput,
            showsRPE: showsRPE,
            showsHeight: showsHeight
        )
    }

    /// Returns `true` only when the exercise physically uses a plyo/squat box (or already has a logged height),
    /// excluding floor mobility drills such as "Hand-Supported Shin Box Switch".
    public static func supportsBoxHeight(exercise: Exercise, set: LoggedSet? = nil) -> Bool {
        if set?.heightValue != nil {
            return true
        }
        if exercise.category == .mobility || exercise.name.localizedCaseInsensitiveContains("shin box") {
            return false
        }
        return exercise.name.localizedCaseInsensitiveContains("box")
    }

    private static func resolveShowsWeight(
        exercise: Exercise,
        set: LoggedSet,
        prescription: SetPrescription?
    ) -> Bool {
        if set.weightValue != nil {
            return true
        }
        if set.setRole == .bwOnly {
            return false
        }
        if exercise.category == .mobility {
            return false
        }
        // Cardio erg machines (Assault Bike, Rowing Ergometer) track time/intervals, not weight.
        if exercise.category == .conditioning && exercise.equipmentType == .machine {
            return false
        }

        switch exercise.equipmentType {
        case .barbell, .dumbbellSingle, .dumbbellPair, .kettlebell, .plate, .medicineBall, .cable, .machine:
            return true
        case .bodyweight, .band, .suspension, .other:
            let nameLower = exercise.name.lowercased()
            if nameLower.contains("weighted") || nameLower.contains("sled") {
                return true
            }
            if let hint = prescription?.loadHint?.lowercased(),
               hint.contains("choice weight") || hint.contains("added weight") {
                return true
            }
            return false
        }
    }
}
