# Gym App — Strength, Repeatable Cycles & Camera VBT

An offline-first universal **iOS / iPadOS** strength-and-conditioning tracker with repeatable multi-week training cycles and portrait side-on **Velocity-Based Training (VBT)** using Apple Vision, CoreML, and one-shot ARKit LiDAR calibration.

## Workspace Layout

```text
Gym_app/
├── Packages/
│   ├── TrainingCore/        # Pure Swift domain models, back-off math, run matching, analytics
│   ├── Persistence/         # GRDB.swift SQLite schema, migrations, sync-ready repositories (Task 4+)
│   ├── VBTMath/             # Pure Swift + Accelerate smoothing, velocity & rep segmentation (Plan 2)
│   └── VBTCamera/           # AVFoundation 60/120fps capture, CoreMotion, Vision/CoreML, LiDAR (Plan 2)
├── ML/
│   └── equipment-detector/  # Python YOLOv8/YOLO11 -> CoreML pipeline (Plan 2)
├── App/                     # Universal SwiftUI iPhone/iPad app (Task 7+)
└── docs/superpowers/
    ├── specs/               # Approved V1 design specification
    └── plans/               # Plan 1 (Core Training) & Plan 2 (Camera VBT)
```

## Running Tests

Pure Swift packages run directly on macOS without booting an iOS Simulator:

```bash
swift test --package-path Packages/TrainingCore
```

## Connecting to Your Private GitHub Repository

After creating an empty **private** repository on GitHub (without README or `.gitignore`), link and push your local `main` branch:

```bash
git remote add origin <your-private-github-repo-url>
git push -u origin main
```
