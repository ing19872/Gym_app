# V1 Design Document: Gym Training, Repeatable Cycles & Camera VBT App

**Date:** 2026-12-17  
**Status:** Ready for Approval (Builder Check Completed)  
**Scope:** Version 1 — Part 1 (Core Training & Cycle Engine) + Part 2 (iOS/iPadOS Camera Velocity Tracker)  
**Future Phases (Architected For, Not Built in V1):** Part 3 (On-Demand Reports & AI Summaries), Part 4 (Web/macOS Coach Dashboard & Admin User-Monitoring Dashboard)

---

## 1. Intent & Why

Build a robust, portfolio-grade (and commercially shippable) strength-and-conditioning and Velocity-Based Training (VBT) platform starting on iOS/iPadOS.

This project solves two concrete frustrations in current market tools:
1. **Broken cycle reruns (TrainHeroic pain point):** Repeating a multi-week training cycle (such as a 4 × 3-week, 3-days/week S&C program) currently forces overwriting old calendar dates or performing tedious manual copies. Users need **immutable, timestamped Cycle Runs** backed by reusable **Program/Cycle Templates** so Cycle 2 can be logged alongside Cycle 1's numbers without ever mutating history.
2. **Fragile, barbell-only camera VBT (Metric Lift / BarSpeed pain points):** Existing camera VBT apps lose sets on processing glitches, fail silently when a tripod shifts, lock tracking behind Pro-only LiDAR hardware, or ignore dumbbells and loose plates entirely. Users need a **reliable, local-first, portrait side-on camera tracker** with big live speed readouts readable from the rack, barbell plate tracking on any iPhone/iPad, and dumbbell/loose-plate tracking with automatic LiDAR scale on supported devices and clean calibration fallback on non-LiDAR devices.

**Engineering & learning intent:** This is explicitly **not** a rushed "vibe-coded" prototype. The user is not in a rush and wants to take reasonable time to learn real software engineering practices—clean modular architecture, relational schema design, unit-tested domain/physics logic, Python → CoreML computer vision, Git/GitHub discipline, and code review—while building a product they will genuinely use in the gym.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals (Version 1)
1. **Universal iOS/iPadOS app** tested on the user's **iPhone 11** (non-LiDAR) and **iPad Pro M2** (LiDAR), built on **MacBook Pro M1 14"**.
2. **Template vs. Cycle Run Engine:**
   - Reusable Program / Cycle Templates (supporting arbitrary week counts and days/week, plus standalone one-off custom sessions).
   - **Full visual in-app Program & Multi-Week Cycle Builder** (so any user can create complex nested programs purely on-device) *plus* **JSON template import/export** (for seeding the user's GPP cycles, backing up, and sharing).
   - Starting a cycle creates a fresh `CycleRun` (Run #1, Run #2, …) that never mutates previous runs.
   - Inline side-by-side reference against the previous run matched by `(cycle_template_id, week_number, day_number, exercise_id)` regardless of actual calendar day trained.
3. **Real-World S&C Workout Expressiveness:**
   - Lettered blocks (`A`, `B`, `C`…) supporting single exercises, supersets, and circuits—including paired exercises with **different set counts** inside the same block (e.g., 8 sets of Hang Power Cleans paired with 7 sets of 2-DB Drop Box Jumps).
   - Per-set prescriptions (not forced uniform sets):
     - Set roles (`Warm-up`, `Build`, `Top Set RM` e.g. `2RM`/`3RM`, `Back-off`, `Hard`, `Bar Only`, `BW Only`, `Working`).
     - Dynamic load prescriptions: **% of Today's Top Set / RM** (e.g., build to `2RM`, then auto-calculate `-10%` / `90%` back-off sets live in the logger), **% of 1RM** (for general users), explicit **RPE targets (1–10)**, and optional **AMRAP** flag.
     - Variable rep ladders (`12 → 10 → 8 → 6`), unilateral (`each`) vs. `total` reps, **timed durations** (`:30`, `5:00`) and duration ranges (`:10–:20`), structured tempo (`5-3-X-0`) or freeform coaching cues (`4 eccentric + 4 regular`).
     - Flexible load/equipment types (Barbell, Single DB, 2-DB per hand, Plate, Medicine Ball, Cable, Machine, Band, Bodyweight +/- optional load) and per-user/per-exercise units (`lb` or `kg`).
4. **Curated Exercise Library & Sports-Science VBT Defaults:**
   - Large bundled, searchable exercise library (~120–150 movements) covering barbell, dumbbell, plate, kettlebell, cable, machine, bodyweight, mobility, and plyometric work, plus user-created custom exercises.
   - Each exercise carries sports-science-grounded defaults for VBT eligibility and movement profile (`standardStrength`, `olympicPull`, `jump`, or `none`) so `[🎥 Track Speed]` surfaces automatically on velocity-appropriate lifts (squats, presses, deadlifts, cleans/snatches, loaded jumps, unilateral split squats/RDLs) and stays out of the way on mobility, isometric holds, and rehab isolations (while still allowing manual opt-in).
5. **Portrait Side-On Camera VBT Engine:**
   - Tripod-mounted vertical (portrait) side-on filming with **large, high-contrast live speed readout** (Mean Velocity m/s, Peak Velocity m/s, Rep Count, live path trace) readable from 2–3 metres away.
   - **Zero-tap CoreML object detection + safe fallbacks:** Train a lightweight **YOLOv8n/YOLO11n → CoreML** detector in Python using public barbell plate & dumbbell datasets (Roboflow Universe / Kaggle) for automatic plate/dumbbell lock-on, paired with **Apple Vision body-pose wrist tracking** and **tap-to-confirm fallback** so unusual gear or dim corners never block a set.
   - **Tiered calibration:** Plate-diameter calibration (default 450 mm) for barbells on any device; **one-shot pre-lift ARKit LiDAR depth calibration** on iPad Pro M2 for dumbbells/loose plates; user-height/skeleton or 2-point reference calibration on iPhone 11.
   - **Movement-specific rep segmentation:** Explicit velocity state machines for `standardStrength`, `olympicPull` (preventing double-counting the pull + catch stand-up on Hang Power Cleans), and `jump` (handling step-off drops and elevated landings on Drop Box Jumps / RDL Jumps).
   - **Unilateral VBT support:** Separate `left`, `right`, or `bilateral` recordings per logged set to support inter-limb asymmetry tracking.
   - **Pre-lift reliability & storage safety:** CoreMotion level/bump detection; local-first saving so logged sets are never lost; **auto-pruning of raw video clips** above a configurable cap (default 5 GB / 30 days) with a per-clip **"Keep Forever" star**, while always preserving rep velocities, ROM, and bar-path trajectories permanently.
6. **Progress Visualisation:**
   - Exercise & cycle progression views showing weight, volume, estimated 1RM, **velocity-at-load trends** across weeks and cycles, and Left/Right velocity asymmetry on unilateral lifts, paired with plain-English delta summaries (e.g., *"95 lb Hang Power Clean: +0.09 m/s (+8.8%) vs Cycle 1 Week 1"*).

### Non-Goals (Deferred to Phase 2+)
- Cloud sync, backend server, authentication, and multi-device sync between iPhone and iPad (Phase 2).
- Web/macOS Coach Dashboard and Admin User-Monitoring Dashboard (Phase 2).
- AI-generated narrative reports and recommendations via Gemini API (Phase 2).
- Android mobile app, Apple Watch companion, social feeds, messaging, or billing/subscriptions.

### Anti-Goals (Failure Modes to Explicitly Prevent)
- **History corruption:** Editing a template or starting a new cycle run must *never* overwrite or alter completed `WorkoutSession` or `LoggedSet` rows.
- **Dropped sets:** A camera tracking failure, thermal throttle, or video write error must *never* lose the lifter's logged weight, reps, or RPE.
- **Disk exhaustion:** Raw 1080p high-fps clips must *never* silently fill a 64 GB iPhone 11 and cause mid-workout write failures.
- **Gym-floor friction:** Logging a normal set must require at most 2 taps; live VBT speed must remain legible from 2–3 metres away without squinting.
- **Hardcoded personal workouts:** The app must never assume a fixed 4×3-week or 3-day/week schedule in code; those are data values inside a flexible template engine.
- **LiDAR lock-in:** Core barbell and dumbbell speed tracking must both function on the non-LiDAR iPhone 11 (with LiDAR enhancing calibration convenience on iPad Pro M2).

---

## 3. Constraints

- **Development hardware:** MacBook Pro M1 14" (2021) running Xcode + Python (for CoreML model training/export).
- **Test devices:** iPad Pro M2 (has LiDAR, M2 Neural Engine, 120Hz) and iPhone 11 (A13, no LiDAR, 60/120fps camera).
- **OS Deployment Target *(Architect's Call)*:** **iOS 17.0+ / iPadOS 17.0+**. Both iPhone 11 and iPad Pro M2 support this; unlocks `@Observable`, Swift Charts, modern Vision/CoreML APIs, and clean SwiftUI navigation without legacy hacks.
- **Version Control *(User-Agreed)*:** Local Git repository synced to a **private GitHub repository** from Day 1, using feature branches, TDD on core modules, and PR/code-review discipline.
- **Offline Operation:** 100% of V1 functionality (including CoreML inference) runs completely on-device with zero internet connectivity.

---

## 4. Approaches Considered & Selected Architecture

Three architectural approaches were evaluated before writing this design:

| Approach | Summary | Trade-offs |
| :--- | :--- | :--- |
| **A. Pure Apple-Native + Local-First SQLite *(Selected)*** | Native Swift + SwiftUI universal iOS/iPadOS app; local-first **SQLite via GRDB.swift** with a sync-ready PostgreSQL-compatible relational schema; AVFoundation + CoreMotion + Apple Vision + Python-trained YOLO→CoreML detector + one-shot ARKit LiDAR + pure Swift/Accelerate VBT math. Phase 2 adds Postgres/Auth backend + Next.js Coach/Admin dashboards + Gemini AI. | **Pros:** Best 60–120 fps camera & battery performance; zero bridge overhead; 100% offline-first; leverages user's SQL & Python skills while teaching modern Swift/iOS architecture.<br>**Cons:** Mobile client is Apple-only; no cross-device sync between iPhone 11 and iPad Pro M2 until Phase 2. |
| **B. SwiftUI Shell + C++/OpenCV VBT Core** | Same SwiftUI + SQLite app, but CV tracking and signal processing written in a portable C++ library with OpenCV bridged via Swift–C++ interop. | **Pros:** Directly uses user's C++; portable CV core for future Android.<br>**Cons:** Heavy Xcode/OpenCV xcframework build complexity & larger app binary; harder to leverage Apple Neural Engine cleanly; slower UI+CV debugging loop. |
| **C. Native SwiftUI + Cloud Backend From Day 1** | Same native iOS stack, plus standing up Auth + PostgreSQL + Sync API alongside V1. | **Pros:** Immediate sync between iPhone 11 and iPad Pro M2; multi-tenant roles live from start.<br>**Cons:** Doubles moving parts and offline-conflict complexity before proving core workout logging and camera VBT in the gym. |

*(Cross-platform frameworks like React Native and Flutter were eliminated early due to native bridge overhead for 60–120 fps camera buffers, Vision/CoreML, and ARKit LiDAR.)*

**Why Approach A was selected:** It delivers the highest technical quality and efficiency on Apple hardware, aligns with the user's goal to learn proper software engineering (including Python → CoreML ML deployment and SQL relational modelling), and builds clean sync seams so Phase 2 attaches additively without rewriting V1.

---

## 5. System Architecture & Module Boundaries

To keep the codebase modular, testable, and fast to iterate on (allowing pure logic & physics tests to run directly on macOS via `swift test` without launching an iOS simulator), the repository is organised as a **modular Swift Package workspace** alongside a clean Python ML pipeline folder:

```text
GymApp/
├── Packages/
│   ├── TrainingCore/        # Pure Swift: Domain models, cycle instantiation, back-off math, run matching, unit conversion, velocity-at-load & asymmetry analytics
│   ├── Persistence/         # GRDB.swift SQLite schema, versioned migrations, Repository protocols & SQLite implementations, JSON seed/import/export
│   ├── VBTMath/             # Pure Swift + Accelerate: calibration math, signal smoothing, movement-profile rep segmentation, velocity/ROM/bar-path extraction
│   └── VBTCamera/           # iOS/iPadOS only: one-shot ARKit LiDAR calibration, AVFoundation capture, CoreMotion stability, CoreML/Vision trackers, auto-pruning clip store
├── ML/
│   └── equipment-detector/  # Python (Ultralytics YOLO): dataset prep (Roboflow/Kaggle), training script, evaluation metrics, CoreML .mlpackage export
├── App/                     # Universal SwiftUI iPhone/iPad UI: Full Program/Cycle Builder, Active Workout Logger, Live VBT HUD, Clip Review, Exercise Library, Progress Charts
└── docs/superpowers/
    ├── specs/               # Design documents
    └── plans/               # Implementation plans (Plan 1: Training Core, Plan 2: Camera VBT)
```

### Dependency Rules (Strict)
- `TrainingCore` depends on **Foundation only** (no UIKit, SwiftUI, GRDB, or AVFoundation).
- `VBTMath` depends on **Foundation + Accelerate only** (deterministic, unit-tested against synthetic trajectories and recorded frame fixtures).
- `Persistence` depends on `TrainingCore` and `GRDB`. All database access from the UI goes through Repository protocols so Phase 2 can layer a `SyncRepository` cleanly.
- `VBTCamera` depends on `VBTMath`, `AVFoundation`, `Vision`, `CoreML`, `CoreMotion`, and conditionally `ARKit` (only during one-shot pre-lift depth calibration when LiDAR is available).
- `App` wires everything together via dependency injection (no hidden global singletons).

---

## 6. Part 1 Design: Core Training & Cycle Engine

### 6.1 Sync-Ready Relational Schema (SQLite via GRDB)
Every table includes `id TEXT PRIMARY KEY` (UUID string), `created_at TEXT` (ISO-8601 UTC), `updated_at TEXT`, and `deleted_at TEXT NULL` (soft delete for Phase 2 cloud sync). User-owned root records include `owner_user_id TEXT NOT NULL` (seeded with a local default user UUID in V1; mapped to real auth accounts with `athlete | coach | admin` roles in Phase 2).

#### Core Tables
1. **`users`**
   - `id`, `display_name`, `role` (`athlete` | `coach` | `admin`), `preferred_weight_unit` (`lb` | `kg`), `height_cm` (nullable; reused for non-LiDAR VBT scale calibration), `video_storage_cap_mb` (default `5120`), `video_retention_days` (default `30`).
2. **`exercises`**
   - `id`, `owner_user_id` (nullable for bundled exercises), `name`, `category` (`strength` | `power` | `conditioning` | `mobility` | `isometric` | `plyometric`), `equipment_type` (`barbell` | `dumbbell_single` | `dumbbell_pair` | `kettlebell` | `plate` | `medicine_ball` | `cable` | `machine` | `band` | `suspension` | `bodyweight` | `other`), `movement_pattern` (`squat` | `hinge` | `push_horizontal` | `push_vertical` | `pull_horizontal` | `pull_vertical` | `olympic` | `core` | `carry` | `mobility` | `jump`), `is_unilateral` (bool), `default_metric` (`reps` | `duration`), `default_vbt_mode` (`barbell_plate` | `dumbbell_pose` | `none`), `vbt_profile` (`standard_strength` | `olympic_pull` | `jump` | `none`), `is_custom` (bool), `notes`.
3. **`programs`** *(optional container grouping multiple blocks, e.g., "4×3-Week S&C Macrocycle")*
   - `id`, `owner_user_id`, `name`, `description`.
4. **`cycle_templates`** *(e.g., "GPP — General Preparation Phase", 3 weeks, 3 days/week)*
   - `id`, `owner_user_id`, `program_id` (nullable), `name`, `order_index`, `weeks_count`, `days_per_week`, `notes`.
5. **`session_templates`** *(either a week/day slot in a cycle, or a standalone custom session when `cycle_template_id` is NULL)*
   - `id`, `owner_user_id`, `cycle_template_id` (nullable), `week_number` (nullable), `day_number` (nullable), `title`, `notes`.
6. **`block_templates`** *(lettered groups `A`, `B`, `C`, … within a session)*
   - `id`, `session_template_id`, `label` (e.g., `"A"`, `"B"`, …), `order_index`, `block_type` (`straight` | `superset` | `circuit`), `notes`.
7. **`exercise_prescriptions`** *(ordered exercises inside a block)*
   - `id`, `block_template_id`, `exercise_id`, `order_index`, `tempo` (nullable string, e.g., `"5-3-X-0"`), `cues` (nullable text), `rest_seconds` (nullable int).
8. **`set_prescriptions`** *(individual set definitions—supports top-set RM + back-off %, ramping RPE, descending reps, warm-up vs. working sets, and mismatched set counts across paired exercises in a superset)*
   - `id`, `exercise_prescription_id`, `set_number`, `set_role` (`warmup` | `build` | `top_set_rm` | `backoff` | `hard` | `bar_only` | `bw_only` | `working`), `target_reps` (nullable int), `reps_scope` (`total` | `each`), `is_amrap` (bool, default false), `target_duration_min_sec` (nullable int), `target_duration_max_sec` (nullable int), `target_rpe` (nullable real, 1.0–10.0), `load_prescription_type` (`manual` | `percent_top_set` | `percent_1rm`), `load_percentage` (nullable real — e.g., `90.0` for `-10%` off today's `top_set_rm` 2RM, or `80.0` for `80% 1RM`), `load_hint` (nullable text, e.g., `"10-20 lb each"`, `"weight optional"`).
9. **`cycle_runs`** *(immutable execution instance of a `cycle_template`)*
   - `id`, `owner_user_id`, `cycle_template_id`, `run_number` (auto-incremented per template: 1, 2, 3…), `started_at`, `completed_at` (nullable), `status` (`active` | `completed` | `abandoned`), `notes`.
10. **`workout_sessions`** *(actual logged workout—belongs to a `cycle_run` OR standalone/freestyle when `cycle_run_id` is NULL)*
    - `id`, `owner_user_id`, `cycle_run_id` (nullable), `session_template_id` (nullable), `week_number` (nullable), `day_number` (nullable), `title_snapshot`, `performed_at`, `completed_at` (nullable), `notes`.
11. **`logged_sets`** *(actual performed set—snapshots key descriptors so future template edits never corrupt history)*
    - `id`, `workout_session_id`, `exercise_id`, `block_label`, `exercise_order`, `set_number`, `set_role`, `weight_value` (nullable real), `weight_unit` (`lb` | `kg`), `is_per_hand` (bool, true for `2-DB` per-hand entry), `reps_completed` (nullable int), `reps_scope` (`total` | `each`), `duration_seconds` (nullable int), `height_value` (nullable real, for box jumps), `height_unit` (`in` | `cm`, nullable), `rpe_actual` (nullable real), `is_completed` (bool), `notes`, `completed_at`.
12. **`vbt_set_recordings`** *(0..N recordings per `logged_set`: normally 1 `bilateral`, or separate `left` and `right` takes for unilateral VBT exercises)*
    - `id`, `logged_set_id`, `limb_side` (`bilateral` | `left` | `right`), `tracking_mode` (`barbell_plate` | `dumbbell_pose` | `coreml_object` | `manual_object`), `vbt_profile` (`standard_strength` | `olympic_pull` | `jump`), `calibration_method` (`plate_diameter` | `lidar_oneshot` | `height_skeleton` | `reference_length`), `calibration_value_mm` (nullable real), `fps` (int), `video_local_path` (nullable — NULL after auto-pruning while metrics & trajectory remain intact), `video_pruned_at` (nullable timestamp), `keep_video_forever` (bool, default false), `raw_trajectory_path` (local compact JSON/binary `(x_px, y_px, t)` trace preserved permanently for recalibration), `mean_velocity_mps` (nullable real), `peak_velocity_mps` (nullable real), `velocity_loss_pct` (nullable real), `mean_rom_cm` (nullable real), `tripod_moved_warning` (bool), `tracking_status` (`ok` | `partial` | `failed` | `pending_refinement`), `device_model`.
13. **`vbt_reps`** *(per-rep breakdown inside a `vbt_set_recording`)*
    - `id`, `vbt_set_recording_id`, `rep_number`, `start_timestamp_sec`, `peak_timestamp_sec`, `end_timestamp_sec`, `mean_velocity_mps`, `peak_velocity_mps`, `rom_cm`, `concentric_duration_ms`, `eccentric_duration_ms`, `bar_path_json` (downsampled metric `(x_m, y_m)` points for visual path rendering), `is_excluded` (bool — excludes false reps such as unracking/reracking and recomputes set aggregates immediately).

### 6.2 Key Behavioural Rules
- **Immutability on Template Edits:** Editing a `cycle_template`, `session_template`, or `set_prescription` affects only *future* unstarted sessions (or future `cycle_runs`). Existing `workout_sessions` and `logged_sets` keep their snapshotted fields untouched.
- **Starting a Repeat Cycle:** Tapping "Start New Run" creates a new `cycle_run` (`run_number = max + 1`) without touching prior runs. Sessions are sequenced by `(week_number, day_number)` and stamped with actual `performed_at` dates—no calendar shifting needed if you train on a different weekday.
- **Live Top-Set Back-Off Auto-Calculation:** When an exercise contains a `top_set_rm` (e.g., `"Build to 2RM"`) followed by `backoff` sets prescribed as `percent_top_set` (e.g., `90%` / `-10%`), logging the `top_set_rm` weight immediately calculates and pre-fills suggested target weights (rounded to the nearest 2.5 lb or 1.25 kg increment) on the back-off sets.
- **Previous-Run Reference Lookup:** When logging `(cycle_template_id, week_number, day_number, exercise_id)` inside Run `N`, the logger fetches the matching sets from the most recent prior run (`run_number < N`). For Run #1 or standalone sessions, it falls back to the most recent completed session containing `exercise_id`.
- **Full Visual Builder + JSON Import/Export:** Users can visually author and reorder `Program → Cycle → Weeks (with "Duplicate Week") → Days → Lettered Blocks → Exercises → Per-Set Prescriptions` on iPhone and iPad, *and* import/export complete cycles via a clean versioned JSON schema (used to load the user's GPP 3-week cycle as ordinary account data rather than hardcoded Swift arrays).
- **Unit Handling *(Architect's Call)*:** Weights are stored in the unit entered (`weight_value` + `weight_unit`) and normalised internally to `kg` (`1 lb = 0.45359237 kg`) inside `TrainingCore` for volume, e1RM, and velocity-at-load analytics.

---

## 7. Part 2 Design: Camera Speed Tracker (VBT)

### 7.1 Capture Pipeline & Performance Architecture
- **Orientation & Framing:** Portrait (vertical) orientation, rear wide camera, tripod-mounted side-on to the lift.
- **Unified Capture Session via One-Shot LiDAR Calibration *(Architect's Call — Builder Check Q1)*:**
  - Because iPadOS cannot run `ARSession` and `AVCaptureSession` concurrently and `.sceneDepth` caps `ARSession` at 60 fps, LiDAR calibration on **iPad Pro M2** runs as a **one-shot pre-lift calibration step** (~0.5–1s brief `ARSession` measuring sagittal-plane distance `Z` to the rack/lifter + camera intrinsics → locks `metersPerPixel = Z / focalLengthPx` → cleanly tears down `ARSession`).
  - Every actual set recording—on both iPad Pro M2 and iPhone 11, at 60 fps or 120 fps—then runs through **one unified `AVCaptureSession` + `AVAssetWriter` pipeline**.
- **Frame Rate & Adaptive iPhone 11 Inference *(Architect's Call — Builder Check Q5)*:**
  - Default **60 fps @ 1080p**, with a **120 fps High-Speed toggle** recommended for ballistic lifts (Hang Power Clean, RDL Jump, Drop Box Jump) in well-lit gyms.
  - `AVAssetWriter` always records the full selected frame rate (60 or 120 fps) to disk with zero dropped frames.
  - Live HUD inference adapts to device headroom: full-rate on M2 and cropped-ROI Barbell tracking; throttled smoothly to 30–60 fps on iPhone 11 (A13) during heavy Pose/CoreML 120 fps capture so the device never thermally throttles. Whenever live HUD skipped frames during a 120 fps capture, stopping the set triggers an automatic ~1–2s offline full-120 fps refinement pass (`pending_refinement → ok`) while the logged set is already safely persisted.
- **Pre-Lift Guardrails:**
  - **CoreMotion Level & Stability:** Displays `[Level ✓]` when pitch/roll is within ±3° of upright. Monitors accelerometer impulses during the set; if the tripod is bumped, sets `tripod_moved_warning = true` and badges the set rather than silently polluting trends.
  - **3-Second Optional Start Delay *(Architect's Call)*:** Lets a solo lifter tap Start and walk 2–3 m back to the rack before recording begins.
  - **Exposure/Focus Lock:** Locks focus and exposure once framed to eliminate lighting flicker.

### 7.2 Detection, Tracking & Calibration Modes
All trackers output raw `(x_px, y_px, timestamp_sec)` trajectories + `metersPerPixel` to `VBTMath`:

1. **Primary Detector — Python-Trained CoreML Equipment Detector (`ML/equipment-detector/`):**
   - Trained in Python using **Ultralytics YOLOv8n / YOLO11n** on open-source barbell plate & dumbbell datasets (Roboflow Universe / Kaggle), targeting classes `{barbell_plate, dumbbell, loose_plate}`, evaluated on held-out gym footage, and exported directly to Apple **CoreML `.mlpackage`** (FP16 / Neural Engine accelerated).
   - Enables **zero-tap automatic target acquisition** when the solo lifter steps into frame with a barbell, dumbbell, or plate.
   - Architecture supports iterative fine-tuning later using real clips captured from the user's own gym.
2. **Built-In Fallbacks (Zero Single Point of Failure):**
   - **Barbell / Round Plate Mode:** If CoreML confidence is low (unusual lighting/plates), falls back to one-tap manual box selection on the stationary plate at setup + `VNTrackObjectRequest` cropped-ROI tracking. Calibrates via `metersPerPixel = knownPlateDiameterMeters / detectedDiameterPixels` (default **450 mm** Olympic bumper, presets for 350 mm / 250 mm / custom).
   - **Dumbbell / Loose-Plate Mode:** Pairs CoreML dumbbell/plate detection with **Apple Vision 2D body pose (`VNDetectHumanBodyPoseRequest`)** tracking the camera-side wrist joint holding the load (resilient to motion blur and dark hex dumbbells). Calibrates via **one-shot LiDAR** on iPad Pro M2, or **user `height_cm` + Vision standing skeleton height / 2-point reference line** on iPhone 11.

### 7.3 Movement-Specific Velocity Math (`VBTMath` — Pure Swift + Accelerate)
1. **Metric Conversion & Smoothing:** Convert pixel coordinates → metric `(x_m, y_m, t)` with upward vertical axis positive; apply zero-phase Savitzky-Golay / low-pass filtering before differentiating to suppress high-fps pixel jitter.
2. **Movement-Profile Rep Segmentation *(Architect's Call — Builder Check Q3)*:**
   - Because generic upward-velocity thresholds misread explosive lifts in the user's actual program, `VBTMath` implements three explicit, unit-tested `VBTProfile` state machines mapped from `exercises.vbt_profile`:
     - **`standard_strength`** (Squats, Bench, Press, Deadlift, RDL, Rows, Split Squats): Detects descent → turnaround → upward concentric phase (`v > 0.08 m/s`, `ROM ≥ 15 cm` default) → top lockout. Measures Mean Concentric Velocity (MCV), Peak Velocity (PV), ROM, concentric/eccentric durations.
     - **`olympic_pull`** (Hang Power Clean, Power Clean, Snatch, Clean Pull): Segments the explosive triple-extension **pull phase** (ending at peak bar height / catch turnover) separately from the subsequent **catch stand-up** so Hang Power Cleans are never double-counted or averaged down by standing up from the catch.
     - **`jump`** (2-DB RDL Jump, Drop Box Jump, Jump Squat, CMJ): Handles initial step-off drop (negative displacement) or countermovement dip → explosive upward propulsion → peak takeoff velocity & jump apex, even when landing on an elevated box.
   - **Set Aggregates:** Set Mean Velocity, Fastest Rep Velocity, and **Velocity Loss %** (`(fastestRep - slowestRep) / fastestRep × 100`), dynamically recomputed whenever a user toggles `is_excluded` on any rep.

### 7.4 Live HUD, Post-Set Review & Video Storage Policy
- **Live Camera HUD (Portrait):**
  - Top bar: Exercise, set number, limb selector (`L / R` when unilateral), lock badge (`[● LOCKED: 450mm]` or `[● LOCKED: LiDAR]`), level status (`[Level ✓]`).
  - Centre-top readout: Extra-large high-contrast **Mean Velocity (`0.94 m/s`)**, secondary **Peak Velocity** and **Rep Count**, legible from 2–3 metres away.
  - Camera preview with target reticle and live bar path trail.
  - Bottom action: `[3s Delay]` toggle + large `[Stop & Save Set]` button.
- **Post-Set Review & Safety Net:**
  - Stopping immediately persists `vbt_set_recordings`, `vbt_reps`, the tiny `raw_trajectory_path`, and the local video clip attached to the `LoggedSet`.
  - Users can scrub the clip with the bar path overlaid, toggle `is_excluded` on a false rep (e.g., unrack), recalibrate plate size/scale without re-tracking video, or star **"Keep Forever"**.
- **Auto-Pruning Storage Manager *(User-Agreed)*:**
  - Runs on app launch / post-workout background cleanup: prunes the oldest unstarred raw `.mov/.mp4` clips whenever total clip storage exceeds the user's cap (default **5 GB**) or clip age exceeds **30 days**, setting `video_local_path = NULL` and `video_pruned_at = now`.
  - **Metrics, `vbt_reps`, and `raw_trajectory_path` (bar path & recalibration data) are never pruned.**

---

## 8. Progress & Analytics (V1)

- **Exercise Progress View:**
  - Overlay Cycle Runs (e.g., Cycle 1 vs. Cycle 2).
  - Swift Charts views: Top weight / estimated 1RM (Epley formula), session volume, **Velocity at Load** (plotting mean velocity across weeks for a chosen load band, e.g., 95 lb ± 5%), and **Left vs. Right Velocity Asymmetry** on unilateral VBT movements.
  - Plain-English delta banner comparing current run to prior run at comparable load.
- **Cycle Run Summary View:**
  - Progress through blocks/weeks/days, sessions completed, and PRs (heaviest load, best 2RM/3RM/5RM, and fastest velocity at a given load).

---

## 9. Phase 2 Extension Seams (Built Into V1, Implemented Later)

- **Cloud Sync (Part 4 Prerequisite):** Every SQLite table mirrors PostgreSQL types with UUID keys, UTC timestamps, soft deletes, and `owner_user_id`. A sync queue / `SyncRepository` attaches in Phase 2 without altering domain models.
- **Coach & Admin Dashboards (Part 4):** Separating `programs` / `cycle_templates` from `cycle_runs` / `workout_sessions` maps directly to a Coach assigning one template to an athlete roster while reviewing run completion and velocity trends on a Next.js web dashboard, and an Admin monitoring active users, sync health, and storage metrics.
- **AI Reports (Part 3):** `TrainingCore` exposes structured `CycleSummaryDTO` and `ExerciseTrendDTO` types so Phase 2 can feed compact cycle + velocity deltas into the Gemini API for on-demand reports.

---

## 10. Summary of Architect's Calls (Please Verify While Reading)

1. **iOS 17.0+ / iPadOS 17.0+** deployment target.
2. **GRDB.swift (SQLite)** over SwiftData for explicit SQL control, predictable migrations, and Phase 2 PostgreSQL parity.
3. **One-shot pre-lift ARKit LiDAR calibration** (then tearing down `ARSession` to run one unified 60/120 fps `AVCaptureSession`) so LiDAR calibration and 120 fps ballistic capture both work cleanly on iPad Pro M2.
4. **Adaptive 120 fps capture on iPhone 11 (A13):** Record full 120 fps to disk, throttle live HUD inference when needed to prevent thermal throttling, and run a fast automatic post-stop refinement pass.
5. **Movement-specific `VBTMath` profiles** (`standard_strength`, `olympic_pull`, `jump`) so Hang Power Cleans and Drop Box Jumps segment accurately instead of double-counting reps.
6. **lb & kg unit support** stored as entered, normalised internally to `kg` for analytics; **Top-Set RM + back-off `%` auto-rounding** to 2.5 lb / 1.25 kg increments.
7. **3-second optional camera start delay** for solo lifters and **15 cm default minimum ROM filter** (profile-configurable).
8. **Two-plan execution split:** After approval, `writing-plans` will produce **Plan 1 (Repo Setup + Core Training Engine + Visual Builder + Logger + Analytics)** and **Plan 2 (Python→CoreML Detector + `VBTMath` + `VBTCamera` + Live HUD + Clip Review & Auto-Pruning)** so each subsystem delivers working, tested software independently.

---

## 11. What's Left to the Builder / Planner

- Exact SwiftUI visual styling, colour tokens, typography scale, and animation polish (guided by `apple-design` during implementation).
- Exact bundled exercise list curation (~120–150 S&C movements including all GPP exercises, tagged with sports-science VBT eligibility & profiles, stored as a versioned JSON seed file).
- Exact filter coefficients for Savitzky-Golay / Butterworth smoothing in `VBTMath` (validated against synthetic ground-truth tests and real iPhone 11 / iPad Pro M2 test clips).
- Selection of the specific open-source Roboflow/Kaggle barbell/dumbbell dataset versions and hyperparameters during Plan 2's ML task.
- GitHub Actions CI workflow configuration once the private repo is initialised.
