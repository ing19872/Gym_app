# Plan 2: Camera Speed Tracker (VBT) & Velocity Analytics Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the offline-first, portrait side-on iOS/iPadOS Velocity-Based Training engine (`VBTMath`, Python → CoreML equipment detector, `VBTCamera`, Live HUD, Post-Set Clip Review with auto-pruning storage, and Velocity-at-Load / L-R Asymmetry charts) and plug it cleanly into Plan 1's Active Workout Logger and Progress views.

**Architecture:** Deterministic physics and movement-profile segmentation live in pure Swift + Accelerate (`VBTMath`, unit-tested natively on macOS). On-device object detection uses a Python-trained Ultralytics YOLOv8n/YOLO11n CoreML `.mlpackage` (`ML/equipment-detector/`) with Apple Vision body-pose wrist tracking and tap-to-confirm fallbacks. `VBTCamera` executes one-shot pre-lift ARKit LiDAR depth calibration on iPad Pro M2 (and plate-diameter / height-skeleton / 2-point reference calibration on iPhone 11), tears down `ARSession`, and records all 60/120 fps sets through a single unified `AVCaptureSession` + `AVAssetWriter` pipeline with adaptive live throttling and automatic post-stop refinement.

**Tech Stack:** Swift 6.4+, Accelerate (`vDSP`), AVFoundation, CoreMotion, Vision, CoreML, ARKit (one-shot LiDAR), SwiftUI, Swift Charts, Python 3 (Ultralytics YOLO, CoreMLTools, PyTest).

**Spec:** [docs/superpowers/specs/2026-12-17-v1-training-and-vbt-design.md](file:///Users/ingnongbualang/Antigravity-Proj/Gym_app/docs/superpowers/specs/2026-12-17-v1-training-and-vbt-design.md)

## Global Constraints

- **Prerequisites:** Plan 1 completed (`TrainingCore`, `Persistence`, `App` shell, and `VBTLauncher` protocol in place).
- **Hardware targets:** Must run cleanly on **iPhone 11** (A13, no LiDAR, 60/120 fps) and **iPad Pro M2** (LiDAR, M2 Neural Engine, 120 fps), **iOS 17.0+ / iPadOS 17.0+**.
- **Strict module dependencies:** `VBTMath` imports `Foundation` + `Accelerate` only; `VBTCamera` depends on `VBTMath` + `TrainingCore` + Apple media/vision/motion frameworks.
- **Unified capture:** Never run `ARSession` concurrently with `AVCaptureSession`; LiDAR runs strictly as a one-shot pre-lift depth calibration step before tearing down `ARSession`.
- **Zero lost sets:** A tracking failure, thermal throttle, or video error must never discard the parent `LoggedSet`; raw trajectories (`raw_trajectory.json`) and `vbt_reps` persist independently of raw video pruning.
- **Auto-pruning policy:** Delete only the oldest unstarred raw video clips when total size exceeds `user.videoStorageCapMB` (default `5120 MB`) or age exceeds `user.videoRetentionDays` (default `30 days`); never delete clips with `keepVideoForever == true`, `raw_trajectory_path`, or `vbt_reps`.
- **Portrait live HUD legibility:** Primary Mean Velocity readout must be extra-large, high-contrast, and legible from 2–3 metres away.

## Review Focus

- **Olympic & jump rep segmentation accuracy:** Hang Power Clean (explosive pull + dip catch + stand-up) must segment only the pull phase without double-counting the catch stand-up; Drop Box Jump (step-off drop + takeoff + elevated landing) must ignore the initial negative step-off and measure concentric takeoff velocity cleanly (pinned in Task 3).
- **High-fps pixel jitter & walk-out rejection:** ±2 px detection noise at 60–120 fps must not cause derivative velocity spikes, and < 15 cm unrack/fidget movements must not register as reps (pinned in Tasks 2 & 3).
- **Tripod tilt & mid-set bump detection:** Tilt beyond ±3° must clear `[Level ✓]` pre-lift, and an accelerometer bump mid-set must set `tripodMovedWarning = true` without crashing recording or discarding the set (pinned in Task 6).
- **iPhone 11 (A13) 120 fps budget & non-LiDAR fallback:** Exceeding the 8.3 ms frame budget during 120 fps live tracking must throttle HUD inference cleanly without dropping `AVAssetWriter` frames, then trigger automatic post-stop refinement (`pendingRefinement → ok`); non-LiDAR devices must fall back seamlessly to plate-diameter or height/reference calibration (pinned in Tasks 5 & 7).
- **Video auto-pruner safety:** Pruning above the storage cap or age cutoff must skip `keepVideoForever == true` clips, delete only unstarred `.mov`/`.mp4` files, mark `videoLocalPath = nil` and `videoPrunedAt`, and keep `rawTrajectoryPath` + `vbt_reps` intact for recalibration and bar-path playback (pinned in Task 8).

---

## File Structure

```text
Gym_app/
├── ML/
│   └── equipment-detector/
│       ├── README.md
│       ├── requirements.txt
│       ├── scripts/
│       │   ├── dataset_config.py
│       │   ├── train.py
│       │   ├── evaluate.py
│       │   └── export_coreml.py
│       └── tests/
│           └── test_pipeline.py
├── Packages/
│   ├── VBTMath/
│   │   ├── Package.swift
│   │   ├── Sources/VBTMath/
│   │   │   ├── Types.swift
│   │   │   ├── ScaleCalibrator.swift
│   │   │   ├── TrajectorySmoother.swift
│   │   │   ├── VelocityCalculator.swift
│   │   │   ├── RepSegmenter.swift
│   │   │   └── SetMetricsAggregator.swift
│   │   └── Tests/VBTMathTests/
│   │       ├── ScaleCalibratorTests.swift
│   │       ├── SmoothingAndVelocityTests.swift
│   │       └── RepSegmenterTests.swift
│   └── VBTCamera/
│       ├── Package.swift
│       ├── Sources/VBTCamera/
│       │   ├── Calibration/
│       │   │   ├── CalibrationProvider.swift
│       │   │   ├── PlateDiameterCalibrator.swift
│       │   │   ├── OneShotLiDARCalibrator.swift
│       │   │   └── ReferenceCalibration.swift
│       │   ├── Motion/
│       │   │   └── TripodStabilityMonitor.swift
│       │   ├── Capture/
│       │   │   └── UnifiedCaptureEngine.swift
│       │   ├── Tracking/
│       │   │   ├── TargetTracker.swift
│       │   │   ├── CoreMLEquipmentTracker.swift
│       │   │   ├── VisionPoseWristTracker.swift
│       │   │   ├── ManualBoxTracker.swift
│       │   │   ├── LiveSessionProcessor.swift
│       │   │   └── OfflineVideoRefiner.swift
│       │   ├── Storage/
│       │   │   └── ClipStorageManager.swift
│       │   └── Resources/
│       │       └── .gitkeep   # Destination for EquipmentDetector.mlpackage
│       └── Tests/VBTCameraTests/
│           ├── CalibrationTests.swift
│           ├── TripodStabilityTests.swift
│           ├── LiveThrottlingAndRefinerTests.swift
│           └── ClipStorageManagerTests.swift
└── App/
    ├── Sources/
    │   ├── VBT/
    │   │   ├── LiveVBTLauncher.swift
    │   │   ├── LiveVBTCameraViewModel.swift
    │   │   ├── LiveVBTCameraView.swift
    │   │   ├── PostSetVBTReviewViewModel.swift
    │   │   └── PostSetVBTReviewView.swift
    │   └── Progress/
    │       └── ExerciseProgressView.swift     # Modified to add Velocity-at-Load & L/R Asymmetry charts
    └── Tests/
        └── VBTReviewViewModelTests.swift
```

---

### Task 1: `VBTMath` Package & Metric Calibration Math

**Files:**
- Create: `Packages/VBTMath/Package.swift`
- Create: `Packages/VBTMath/Sources/VBTMath/Types.swift`
- Create: `Packages/VBTMath/Sources/VBTMath/ScaleCalibrator.swift`
- Test: `Packages/VBTMath/Tests/VBTMathTests/ScaleCalibratorTests.swift`

**Interfaces:**
- Produces:
  - `RawTrackSample(timestampSec: Double, xPx: Double, yPx: Double, confidence: Double)`
  - `MetricTrackSample(timestampSec: Double, xMeters: Double, yMeters: Double)`
  - `ScaleCalibrator.metersPerPixel(plateDiameterMeters: Double, detectedDiameterPx: Double) throws -> Double`
  - `ScaleCalibrator.metersPerPixel(depthMeters: Double, focalLengthPx: Double) throws -> Double`
  - `ScaleCalibrator.metersPerPixel(referenceMeters: Double, pixelDistance: Double) throws -> Double`
  - `ScaleCalibrator.convertToMetric(samples: [RawTrackSample], metersPerPixel: Double, frameHeightPx: Double) -> [MetricTrackSample]`

- [ ] **Step 1: Create `Packages/VBTMath/Package.swift` and failing calibration tests**

Configure `swift-tools-version: 6.0`, platforms `[.iOS(.v17), .macOS(.v14)]`, zero third-party dependencies. Write `ScaleCalibratorTests.swift`:
```swift
import Testing
@testable import VBTMath

@Test func computesScaleFromStandard450mmPlate() throws {
    let mpp = try ScaleCalibrator.metersPerPixel(plateDiameterMeters: 0.450, detectedDiameterPx: 180.0)
    #expect(abs(mpp - 0.0025) < 1e-6)
}

@Test func computesScaleFromLiDARDepthAndFocalLength() throws {
    let mpp = try ScaleCalibrator.metersPerPixel(depthMeters: 2.5, focalLengthPx: 1400.0)
    #expect(abs(mpp - (2.5 / 1400.0)) < 1e-6)
}

@Test func flipsImageYSoUpwardMovementIsPositiveMeters() {
    let samples = [
        RawTrackSample(timestampSec: 0.0, xPx: 500, yPx: 1200, confidence: 1.0),
        RawTrackSample(timestampSec: 0.5, xPx: 500, yPx: 800, confidence: 1.0)
    ]
    let metric = ScaleCalibrator.convertToMetric(samples: samples, metersPerPixel: 0.002, frameHeightPx: 1920)
    #expect(abs((metric[1].yMeters - metric[0].yMeters) - 0.80) < 1e-6)
}

@Test func rejectsZeroOrNegativeCalibrationInputs() {
    #expect(throws: CalibrationError.invalidScaleInput) {
        _ = try ScaleCalibrator.metersPerPixel(plateDiameterMeters: 0.45, detectedDiameterPx: 0)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --package-path Packages/VBTMath`
Expected: FAIL.

- [ ] **Step 3: Implement `Types.swift` and `ScaleCalibrator.swift`**

Ensure all types are `Sendable`, guard `<= 0` inputs with `CalibrationError.invalidScaleInput`, and flip image Y (`(frameHeightPx - yPx) * metersPerPixel`) so moving upward on screen produces positive `yMeters`.

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --package-path Packages/VBTMath`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/VBTMath
git commit -m "feat(vbt-math): add metric calibration and coordinate conversion"
```

---

### Task 2: Signal Smoothing & Velocity Differentiation (`VBTMath`)

**Files:**
- Create: `Packages/VBTMath/Sources/VBTMath/TrajectorySmoother.swift`
- Create: `Packages/VBTMath/Sources/VBTMath/VelocityCalculator.swift`
- Test: `Packages/VBTMath/Tests/VBTMathTests/SmoothingAndVelocityTests.swift`

**Interfaces:**
- Consumes: `MetricTrackSample`.
- Produces:
  - `VelocitySample(timestampSec: Double, xMeters: Double, yMeters: Double, vyMps: Double, resultantMps: Double)`
  - `TrajectorySmoother.smooth(_ samples: [MetricTrackSample], windowSize: Int) -> [MetricTrackSample]`
  - `VelocityCalculator.computeVelocity(from samples: [MetricTrackSample], smoothingWindow: Int) -> [VelocitySample]`

- [ ] **Step 1: Write failing tests covering Review Focus #2 (jitter suppression)**

In `SmoothingAndVelocityTests.swift`, synthesize a 60 fps and 120 fps sine trajectory `y(t) = 0.35 * (1 - cos(π * t / 0.7))` (0.70 m ROM in 0.70 s → true mean concentric velocity `1.00 m/s`, true peak velocity `π * 0.35 / 0.70 ≈ 1.5708 m/s`) plus deterministic ±2 px (`±0.004 m`) alternating jitter. Assert smoothed peak velocity is within `±3%` of `1.5708 m/s` and mean concentric velocity is within `±2%` of `1.00 m/s`.

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --package-path Packages/VBTMath`
Expected: FAIL.

- [ ] **Step 3: Implement `TrajectorySmoother` (Savitzky-Golay polynomial order 2 via `Accelerate`/`vDSP` convolution) and `VelocityCalculator` (central finite difference)**

Default `smoothingWindow`: odd window scaled to sample rate (e.g., 9 samples @ 60 fps, 15 samples @ 120 fps), gracefully clamping for short arrays.

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --package-path Packages/VBTMath`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/VBTMath
git commit -m "feat(vbt-math): add Savitzky-Golay smoothing and velocity differentiation"
```

---

### Task 3: Movement-Profile Rep Segmentation & Set Metrics (`VBTMath`)

**Files:**
- Create: `Packages/VBTMath/Sources/VBTMath/RepSegmenter.swift`
- Create: `Packages/VBTMath/Sources/VBTMath/SetMetricsAggregator.swift`
- Test: `Packages/VBTMath/Tests/VBTMathTests/RepSegmenterTests.swift`

**Interfaces:**
- Consumes: `VelocitySample`.
- Produces:
  - `SegmentationProfile` (`standardStrength`, `olympicPull`, `jump`)
  - `SegmentedRep(repNumber: Int, startTimestampSec: Double, peakTimestampSec: Double, endTimestampSec: Double, meanVelocityMps: Double, peakVelocityMps: Double, romCm: Double, concentricDurationMs: Int, eccentricDurationMs: Int, barPath: [(xMeters: Double, yMeters: Double)])`
  - `RepSegmenter.segment(samples: [VelocitySample], profile: SegmentationProfile, minRomMeters: Double) -> [SegmentedRep]`
  - `SetMetricsSummary(meanVelocityMps: Double, peakVelocityMps: Double, velocityLossPct: Double, meanRomCm: Double, includedRepCount: Int)`
  - `SetMetricsAggregator.summarize(reps: [SegmentedRep], excludedRepNumbers: Set<Int>) -> SetMetricsSummary?`

- [ ] **Step 1: Write failing tests covering Review Focus #1 and #2**

In `RepSegmenterTests.swift`:
1. `standardStrength`: 3 synthetic squats (0.65 m ROM) preceded by an 8 cm walk-out fidget → detects exactly **3 reps**, rejects the 8 cm fidget, computes accurate mean/peak velocity and velocity loss %.
2. `olympicPull`: synthetic Hang Power Clean (explosive pull `0.75 m` @ `1.35 m/s` → brief catch dip `-0.18 m` → slower stand-up `+0.25 m` @ `0.55 m/s`) → detects exactly **1 rep**, with `meanVelocityMps` matching the pull phase (`~1.35 m/s`), NOT double-counted and NOT averaged down by the stand-up.
3. `jump`: synthetic 2-DB Drop Box Jump (step-off drop `-0.40 m` → rapid braking → explosive upward propulsion `+0.55 m` → landing on box `+0.45 m` higher than floor) → detects exactly **1 rep** measuring the upward propulsion phase.
4. `SetMetricsAggregator`: excluding rep #1 updates `meanVelocityMps`, `peakVelocityMps`, and `velocityLossPct` instantly.

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --package-path Packages/VBTMath`
Expected: FAIL.

- [ ] **Step 3: Implement `RepSegmenter` (three explicit state machines) and `SetMetricsAggregator`**

- `standardStrength`: onset `vy > 0.08 m/s`, concentric end when `vy <= 0.03 m/s`, accept if `rom >= minRomMeters` (default `0.15 m`), track preceding eccentric window.
- `olympicPull`: onset `vy > 0.15 m/s`, end at pull apex (`vy <= 0.05 m/s` after high peak velocity `>= 0.70 m/s`), enter a post-catch cooldown window ignoring the slower recovery stand-up until bar returns below starting pull zone.
- `jump`: detect downward drop/countermovement (`vy < -0.15 m/s`) → turnaround (`vy` crosses `> 0.15 m/s`) → propulsion end at peak takeoff/apex, ignoring landing oscillation.
- Downsample `barPath` per rep to ≤ 60 points for smooth Canvas rendering and compact JSON storage.

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --package-path Packages/VBTMath`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/VBTMath
git commit -m "feat(vbt-math): add movement-profile rep segmentation and set metrics aggregator"
```

---

### Task 4: Python → CoreML Equipment Detector Pipeline (`ML/equipment-detector/`)

**Files:**
- Create: `ML/equipment-detector/README.md`
- Create: `ML/equipment-detector/requirements.txt`
- Create: `ML/equipment-detector/scripts/dataset_config.py`
- Create: `ML/equipment-detector/scripts/train.py`
- Create: `ML/equipment-detector/scripts/evaluate.py`
- Create: `ML/equipment-detector/scripts/export_coreml.py`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Resources/.gitkeep`
- Test: `ML/equipment-detector/tests/test_pipeline.py`

**Interfaces:**
- Produces:
  - Canonical class schema `CLASSES = {0: "barbell_plate", 1: "dumbbell", 2: "loose_plate"}`.
  - `dataset_config.remap_labels(raw_lines: list[str], source_map: dict[int, int]) -> list[str]` (normalises heterogeneous Roboflow/Kaggle class IDs into the 3 canonical classes).
  - CLI commands documented in `README.md`: dataset download from Roboflow Universe / Kaggle, `train.py` (`yolov8n.pt` / `yolo11n.pt`, Apple Silicon `device="mps"`), `evaluate.py` (mAP50 / precision / recall report), and `export_coreml.py` exporting `EquipmentDetector.mlpackage` (`nms=True`, `imgsz=640`, FP16) into `Packages/VBTCamera/Sources/VBTCamera/Resources/`.

- [ ] **Step 1: Write failing Python tests in `ML/equipment-detector/tests/test_pipeline.py`**

Test `remap_labels` maps mixed Roboflow/Kaggle class indices cleanly into `{0, 1, 2}`, drops unrelated classes (e.g., `person`, `rack`), preserves normalised `(cx, cy, w, h)` coordinates, and validates `write_data_yaml` produces exact Ultralytics YAML.

- [ ] **Step 2: Run `pytest` to verify it fails**

Run: `python3 -m pytest ML/equipment-detector/tests/test_pipeline.py -v`
Expected: FAIL with module not found.

- [ ] **Step 3: Implement `dataset_config.py`, `train.py`, `evaluate.py`, `export_coreml.py`, `requirements.txt`, and `README.md`**

Include pinned `ultralytics`, `coremltools`, `pyyaml`, `pytest` in `requirements.txt` and clear instructions in `README.md` for running training on the MacBook Pro M1 GPU (`mps`) and exporting `EquipmentDetector.mlpackage`.

- [ ] **Step 4: Run `pytest` to verify it passes**

Run: `python3 -m pytest ML/equipment-detector/tests/test_pipeline.py -v`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add ML/equipment-detector Packages/VBTCamera/Sources/VBTCamera/Resources/.gitkeep
git commit -m "feat(ml): add Python YOLOv8/YOLO11 to CoreML equipment detector pipeline"
```

---

### Task 5: `VBTCamera` Package — Calibration Providers (One-Shot LiDAR + Non-LiDAR Fallbacks)

**Files:**
- Create: `Packages/VBTCamera/Package.swift`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Calibration/CalibrationProvider.swift`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Calibration/PlateDiameterCalibrator.swift`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Calibration/OneShotLiDARCalibrator.swift`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Calibration/ReferenceCalibration.swift`
- Test: `Packages/VBTCamera/Tests/VBTCameraTests/CalibrationTests.swift`

**Interfaces:**
- Consumes: `VBTMath.ScaleCalibrator`, `TrainingCore.CalibrationMethod`.
- Produces:
  - `CalibrationResult(metersPerPixel: Double, method: CalibrationMethod, calibrationValueMm: Double?)`
  - `PlateDiameterPreset` (`olympic450mm`, `bumper350mm`, `small250mm`, `custom(mm: Double)`)
  - `OneShotLiDARCalibrator.calibrate(targetNormalizedPoint: CGPoint, timeoutSec: Double) async throws -> CalibrationResult` (runs `ARSession` with `.sceneDepth`, computes median depth across a 5×5 neighbourhood at target point to reject depth-map noise, reads `intrinsics.columns.1.y` focal length, **immediately pauses/tears down `ARSession`** before returning).
  - `CalibrationStrategyResolver.recommendedMethod(trackingMode: TrackingMode, supportsLiDAR: Bool, userHeightCm: Double?) -> CalibrationMethod`

- [ ] **Step 1: Create `Packages/VBTCamera/Package.swift` and failing calibration tests covering Review Focus #4**

In `CalibrationTests.swift`, test:
1. `CalibrationStrategyResolver` selects `.plateDiameter` for `.barbellPlate` on all devices, `.lidarOneshot` for `.dumbbellPose` when `supportsLiDAR == true` (iPad Pro M2), `.heightSkeleton` when `supportsLiDAR == false` and `userHeightCm != nil` (iPhone 11), and `.referenceLength` when height is unset.
2. `OneShotLiDARCalibrator.medianDepth(from:)` rejects background wall outliers (e.g., `[2.4, 2.42, 2.41, 4.9, 2.39] → 2.41`).

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --package-path Packages/VBTCamera` (or via `xcodebuild test` if iOS-only SDK symbols require iOS Simulator destination; guard `ARKit` with `#if canImport(ARKit) && os(iOS)` so pure calibration math also tests cleanly on macOS).
Expected: FAIL.

- [ ] **Step 3: Implement all calibration providers**

Ensure `OneShotLiDARCalibrator` guarantees `arSession.pause()` in a `defer` block so the rear camera is always released before `AVCaptureSession` starts.

- [ ] **Step 4: Run tests to verify pass**

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/VBTCamera
git commit -m "feat(vbt-camera): add one-shot LiDAR calibration and iPhone 11 fallback calibrators"
```

---

### Task 6: `VBTCamera` — CoreMotion Stability Monitor & Unified 60/120 fps Capture Engine

**Files:**
- Create: `Packages/VBTCamera/Sources/VBTCamera/Motion/TripodStabilityMonitor.swift`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Capture/UnifiedCaptureEngine.swift`
- Test: `Packages/VBTCamera/Tests/VBTCameraTests/TripodStabilityTests.swift`

**Interfaces:**
- Consumes: `AVFoundation`, `CoreMotion`.
- Produces:
  - `StabilityState(isLevel: Bool, tiltDegrees: Double, tripodMovedWarning: Bool)`
  - `TripodStabilityMonitor` (pure evaluation helper `evaluate(gravityX: Double, gravityY: Double, gravityZ: Double, userAccelMagnitude: Double, isRecording: Bool) -> StabilityState`, plus live `CMMotionManager` driver).
  - `CaptureConfiguration(targetFPS: Int, startDelaySeconds: Int, lockFocusAndExposure: Bool)`
  - `UnifiedCaptureEngine` (portrait 1080p @ 60 or 120 fps `AVCaptureSession`, zero-drop `AVAssetWriter` MP4/MOV writer, focus/exposure lock, async frame stream + clean `stopRecording() async throws -> URL`).

- [ ] **Step 1: Write failing tests covering Review Focus #3**

In `TripodStabilityTests.swift`, test:
1. Upright portrait within `±3.0°` reports `isLevel == true`; `4.5°` tilt reports `isLevel == false`.
2. During recording, an impulse `userAccelMagnitude > 0.18 G` flips `tripodMovedWarning = true` and stays latched `true` for the rest of the set until reset.
3. Pre-recording movement (`isRecording == false`) does NOT latch `tripodMovedWarning`.

- [ ] **Step 2: Run test to verify it fails**

Expected: FAIL.

- [ ] **Step 3: Implement `TripodStabilityMonitor` and `UnifiedCaptureEngine`**

Pin `AVCaptureDevice` format selection to pick highest resolution `1080p` supporting requested `targetFPS` (gracefully falling back to `60 fps` if a device format doesn't support `120 fps`). Always run `AVAssetWriter` on a dedicated serial queue so live Vision inference never blocks video encoding.

- [ ] **Step 4: Run tests to verify pass**

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/VBTCamera
git commit -m "feat(vbt-camera): add CoreMotion tripod monitor and unified 60/120fps capture engine"
```

---

### Task 7: `VBTCamera` — CoreML/Vision/Manual Trackers & Adaptive 120 fps Refinement

**Files:**
- Create: `Packages/VBTCamera/Sources/VBTCamera/Tracking/TargetTracker.swift`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Tracking/CoreMLEquipmentTracker.swift`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Tracking/VisionPoseWristTracker.swift`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Tracking/ManualBoxTracker.swift`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Tracking/LiveSessionProcessor.swift`
- Create: `Packages/VBTCamera/Sources/VBTCamera/Tracking/OfflineVideoRefiner.swift`
- Test: `Packages/VBTCamera/Tests/VBTCameraTests/LiveThrottlingAndRefinerTests.swift`

**Interfaces:**
- Consumes: `VBTMath`, `TrainingCore.VBTProfile`, `TrainingCore.TrackingMode`.
- Produces:
  - `TargetTracker` protocol (`process(pixelBuffer: CVPixelBuffer, timestampSec: Double) -> RawTrackSample?`, `reset()`)
  - `CoreMLEquipmentTracker` (loads bundled `EquipmentDetector.mlpackage` when present, picks highest-confidence matching class with nearest-centroid track lock; returns unavailable cleanly if model file not yet exported so fallback trackers take over).
  - `VisionPoseWristTracker` (`VNDetectHumanBodyPoseRequest`, selects camera-side wrist joint with confidence ≥ 0.4).
  - `ManualBoxTracker` (`VNTrackObjectRequest` initialised from user tap bounding box).
  - `LiveSessionProcessor` (non-blocking single-in-flight inference gate: drops excess frames from *live HUD* when chip is busy while incrementing `skippedLiveFrameCount`, emits throttled live `LiveHUDMetrics` to UI).
  - `OfflineVideoRefiner.refine(videoURL: URL, tracker: any TargetTracker, metersPerPixel: Double, frameHeightPx: Double, profile: SegmentationProfile) async throws -> RefinementResult` (reads all frames via `AVAssetReader`, produces full-rate `[RawTrackSample]` + `[SegmentedRep]` + `SetMetricsSummary`).

- [ ] **Step 1: Write failing tests covering Review Focus #4**

In `LiveThrottlingAndRefinerTests.swift`, inject a mock `TargetTracker` with a simulated 15 ms processing delay into `LiveSessionProcessor` fed at 120 fps (8.3 ms interval). Assert:
1. `LiveSessionProcessor` never queues unboundedly or deadlocks, skips frames cleanly (`skippedLiveFrameCount > 0`), and sets `needsPostStopRefinement == true`.
2. When a fast tracker finishes within 4 ms, `skippedLiveFrameCount == 0` and `needsPostStopRefinement == false`.
3. `CoreMLEquipmentTracker.selectBestDetection(...)` keeps lock on the active moving plate rather than jumping to a static background weight-horn plate.

- [ ] **Step 2: Run test to verify it fails**

Expected: FAIL.

- [ ] **Step 3: Implement all trackers, `LiveSessionProcessor`, and `OfflineVideoRefiner`**

- [ ] **Step 4: Run tests to verify pass**

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/VBTCamera
git commit -m "feat(vbt-camera): add CoreML/Vision/manual trackers, live throttling, and 120fps refiner"
```

---

### Task 8: Local Clip Store & Auto-Pruning Storage Manager (`VBTCamera`)

**Files:**
- Create: `Packages/VBTCamera/Sources/VBTCamera/Storage/ClipStorageManager.swift`
- Test: `Packages/VBTCamera/Tests/VBTCameraTests/ClipStorageManagerTests.swift`

**Interfaces:**
- Consumes: `TrainingCore.VBTSetRecording`, `VBTMath.RawTrackSample`.
- Produces:
  - `ClipMetadataStore` protocol (`fetchUnstarredRecordingsWithVideoOrderedOldestFirst() async throws -> [VBTSetRecording]`, `markVideoPruned(recordingId: UUID, prunedAt: Date) async throws` — conformed to by `SQLiteVBTRecordingRepository` in `App/` so `VBTCamera` stays decoupled from GRDB).
  - `ClipStorageManager.saveTrajectory(_ samples: [RawTrackSample], recordingId: UUID) throws -> String` (returns relative path)
  - `ClipStorageManager.loadTrajectory(relativePath: String) throws -> [RawTrackSample]`
  - `ClipStorageManager.totalVideoBytes() -> Int64`
  - `ClipStorageManager.pruneIfNeeded(capMB: Int, maxAgeDays: Int, now: Date, store: any ClipMetadataStore) async throws -> PruneReport`

- [ ] **Step 1: Write failing tests covering Review Focus #5**

In `ClipStorageManagerTests.swift`, create a temp directory with 3 dummy `.mov` files (40 days old unstarred, 10 days old starred `keepVideoForever = true`, 2 days old unstarred) and corresponding `raw_trajectory.json` files + DB rows. Run `pruneIfNeeded(capMB: 1, maxAgeDays: 30, ...)`. Assert:
1. The 40-day unstarred `.mov` is deleted and its DB row has `videoLocalPath == nil` and `videoPrunedAt != nil`.
2. The starred `.mov` is preserved on disk.
3. All 3 `raw_trajectory.json` files and all `vbt_reps` rows remain intact and readable.

- [ ] **Step 2: Run test to verify it fails**

Expected: FAIL.

- [ ] **Step 3: Implement `ClipStorageManager`**

Prune in two passes: (1) unstarred clips older than `maxAgeDays`, then (2) oldest remaining unstarred clips until `totalVideoBytes <= capMB * 1_048_576`.

- [ ] **Step 4: Run tests to verify pass**

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/VBTCamera
git commit -m "feat(vbt-camera): add local clip storage and auto-pruning manager"
```

---

### Task 9: Live Portrait VBT Camera HUD & Post-Set Clip Review UI (`App/`)

**Files:**
- Modify: `project.yml` (link `Packages/VBTMath` and `Packages/VBTCamera`, add `NSCameraUsageDescription` and `NSMotionUsageDescription`)
- Modify: `App/Sources/AppContainer.swift` (inject `LiveVBTLauncher` and `ClipStorageManager`; trigger background `pruneIfNeeded` on launch)
- Create: `App/Sources/VBT/LiveVBTLauncher.swift`
- Create: `App/Sources/VBT/LiveVBTCameraViewModel.swift`
- Create: `App/Sources/VBT/LiveVBTCameraView.swift`
- Create: `App/Sources/VBT/PostSetVBTReviewViewModel.swift`
- Create: `App/Sources/VBT/PostSetVBTReviewView.swift`
- Test: `App/Tests/VBTReviewViewModelTests.swift`

**Interfaces:**
- Consumes: `VBTCamera`, `VBTMath`, `VBTRecordingRepository`, `UserRepository`.
- Produces:
  - `LiveVBTCameraView`: Portrait preview, top status bar (exercise, set #, `L/R` picker if `exercise.isUnilateral`, `[● LOCKED]` badge, `[Level ✓]` badge, `60/120 fps` toggle, calibrate button), extra-large high-contrast Mean Velocity (`>= 72pt` bold monospaced digits), Peak Velocity & Rep Count, live bar path Canvas overlay, `[3s Delay]` toggle, `[Stop & Save Set]` button.
  - `PostSetVBTReviewView`: Video scrubber with bar-path overlay (gracefully renders bar-path-only canvas when `videoLocalPath == nil`), per-rep list with `isExcluded` toggle, plate-size/scale recalibration button (re-runs `VBTMath` on `raw_trajectory.json` without needing video!), `"Keep Forever"` star toggle, and tripod-bump warning banner if `tripodMovedWarning == true`.

- [ ] **Step 1: Write failing ViewModel tests in `App/Tests/VBTReviewViewModelTests.swift`**

Test:
1. Toggling `isExcluded` on Rep #1 updates displayed `meanVelocityMps` and `velocityLossPct` and persists to `VBTRecordingRepository`.
2. Recalibrating plate diameter from `450 mm` to `350 mm` when `videoLocalPath == nil` (pruned clip) reloads `raw_trajectory.json`, recomputes scaled velocities via `VBTMath`, and saves updated `vbt_reps`.
3. Toggling `"Keep Forever"` persists `keepVideoForever = true`.

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodegen generate && xcodebuild test -project GymApp.xcodeproj -scheme GymApp -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:GymAppTests/VBTReviewViewModelTests`
Expected: FAIL.

- [ ] **Step 3: Implement `LiveVBTLauncher`, `LiveVBTCameraViewModel/View`, and `PostSetVBTReviewViewModel/View`, and wire `AppContainer`**

- [ ] **Step 4: Run tests to verify pass**

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add project.yml App/Sources App/Tests/VBTReviewViewModelTests.swift
git commit -m "feat(app): add live portrait VBT camera HUD and post-set clip review"
```

---

### Task 10: Velocity-at-Load & L/R Asymmetry Charts + End-to-End Verification (`App/`)

**Files:**
- Modify: `App/Sources/Progress/ProgressViewModel.swift`
- Modify: `App/Sources/Progress/ExerciseProgressView.swift`
- Modify: `App/Sources/Settings/SettingsView.swift` (add live video storage meter + manual "Prune Unstarred Clips Now" button)
- Modify: `App/Tests/ProgressViewModelTests.swift`

**Interfaces:**
- Consumes: `VBTRecordingRepository`, `RunComparisonEngine`, `ClipStorageManager`.
- Produces: Velocity-at-Load chart (load-band selector ±5%, Cycle 1 vs Cycle 2 overlay, plain-English delta banner), Left vs. Right Velocity Asymmetry chart for unilateral exercises, and Settings storage dashboard.

- [ ] **Step 1: Write failing ViewModel tests in `App/Tests/ProgressViewModelTests.swift`**

Test:
1. Building Velocity-at-Load series filters recordings within `±5%` of selected load and produces the expected plain-English delta banner across Cycle 1 vs Cycle 2.
2. Building Left vs. Right asymmetry data pairs `left` and `right` recordings on a unilateral exercise and computes `asymmetryPercentage`.

- [ ] **Step 2: Run test to verify it fails**

Expected: FAIL.

- [ ] **Step 3: Implement Velocity-at-Load chart, L/R Asymmetry chart, and Settings storage meter**

- [ ] **Step 4: Run full V1 automated verification suite**

Run:
```bash
swift test --package-path Packages/TrainingCore
swift test --package-path Packages/Persistence
swift test --package-path Packages/VBTMath
swift test --package-path Packages/VBTCamera
python3 -m pytest ML/equipment-detector/tests -v
xcodebuild test -project GymApp.xcodeproj -scheme GymApp -destination 'platform=iOS Simulator,name=iPhone 16'
```
Expected: All Swift, Python, and iOS Simulator test suites PASS.

- [ ] **Step 5: Physical Device Validation Checklist (iPhone 11 & iPad Pro M2)**

Verify manually on real hardware (side-on tripod, vertical portrait):
- [ ] iPad Pro M2: One-shot LiDAR calibration completes in < 1.5 s, tears down `ARSession`, and records 120 fps 2-DB Drop Box Jump & Hang Power Clean without dropped frames.
- [ ] iPhone 11: Barbell 450 mm plate lock-on tracks 60 fps and 120 fps cleanly with live HUD legible from 2.5 m; Dumbbell height/reference fallback calibrates without LiDAR; post-stop 120 fps refinement finishes cleanly without thermal crash.
- [ ] Deliberate tripod bump mid-set triggers `tripodMovedWarning` while preserving the logged set.

- [ ] **Step 6: Commit**

```bash
git add App/Sources App/Tests
git commit -m "feat(app): add velocity-at-load and asymmetry charts completing Plan 2"
```
