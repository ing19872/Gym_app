import TrainingCore

extension ExerciseCategory {
    public var displayName: String {
        switch self {
        case .strength: "Strength"
        case .power: "Power"
        case .conditioning: "Conditioning"
        case .mobility: "Mobility"
        case .isometric: "Isometric"
        case .plyometric: "Plyometric"
        }
    }
}

extension EquipmentType {
    public var displayName: String {
        switch self {
        case .barbell: "Barbell"
        case .dumbbellSingle: "Single Dumbbell"
        case .dumbbellPair: "Pair of Dumbbells"
        case .kettlebell: "Kettlebell"
        case .plate: "Weight Plate"
        case .medicineBall: "Medicine Ball"
        case .cable: "Cable"
        case .machine: "Machine"
        case .band: "Resistance Band"
        case .suspension: "Suspension (TRX / Rings)"
        case .bodyweight: "Bodyweight"
        case .other: "Other"
        }
    }
}

extension MovementPattern {
    public var displayName: String {
        switch self {
        case .squat: "Squat"
        case .hinge: "Hinge"
        case .pushHorizontal: "Horizontal Push"
        case .pushVertical: "Vertical Push"
        case .pullHorizontal: "Horizontal Pull"
        case .pullVertical: "Vertical Pull"
        case .olympic: "Olympic"
        case .core: "Core"
        case .carry: "Carry"
        case .mobility: "Mobility"
        case .jump: "Jump / Plyometric"
        }
    }
}

extension VBTMode {
    public var displayName: String {
        switch self {
        case .barbellPlate: "Barbell Plate"
        case .dumbbellPose: "Dumbbell / Pose"
        case .none: "Off"
        }
    }
}

extension VBTProfile {
    public var displayName: String {
        switch self {
        case .standardStrength: "Strength"
        case .olympicPull: "Olympic Pull"
        case .jump: "Jump"
        case .none: "None"
        }
    }
}
