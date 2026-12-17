# Plan 1: Core Training & Repeatable Cycle Engine Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the offline-first universal iOS/iPadOS training engine (`TrainingCore`, `Persistence`, and SwiftUI `App`) supporting reusable multi-week cycle templates, immutable Cycle Runs, full visual program authoring + JSON import/export, real-world S&C set prescriptions (including Top-Set RM + `%` back-off auto-calculation), and progress charts.

**Architecture:** Modular Swift 6 workspace (`TrainingCore` pure Foundation package, `Persistence` GRDB.swift SQLite package with sync-ready UUID/soft-delete schema, and universal SwiftUI `App` target generated via `project.yml`). Pure domain and database tests run natively on macOS via `swift test`, while the iOS/iPadOS app wires repositories via dependency injection and reserves a clean `VBTLauncher` protocol seam for Plan 2.

**Tech Stack:** Swift 6.4+, SwiftUI, Swift Charts, Swift Testing (`Testing`), GRDB.swift (SQLite), Xcode 27.3 / XcodeGen (`project.yml`), Git / Private GitHub repo.

**Spec:** [docs/superpowers/specs/2026-12-17-v1-training-and-vbt-design.md](file:///Users/ingnongbualang/Antigravity-Proj/Gym_app/docs/superpowers/specs/2026-12-17-v1-training-and-vbt-design.md)

## Global Constraints

- Universal iOS/iPadOS deployment target: **iOS 17.0+ / iPadOS 17.0+** (tested on iPhone 11 and iPad Pro M2).
- **100% offline-first** operation; zero internet required for V1.
- **Strict module dependencies:** `TrainingCore` imports `Foundation` only; `Persistence` depends only on `TrainingCore` + `GRDB`; `App` injects repository protocols (no hidden global singletons).
- **Sync-ready SQLite schema:** Every table uses `id TEXT PRIMARY KEY` (UUID string), `created_at TEXT` (ISO-8601 UTC), `updated_at TEXT`, and `deleted_at TEXT NULL`; user-owned root tables include `owner_user_id TEXT NOT NULL`.
- **Immutability:** Editing a `CycleTemplate`, `SessionTemplate`, or `SetPrescription` must never mutate existing `WorkoutSession` or `LoggedSet` rows.
- **No hardcoded user workouts:** The user's GPP cycle loads via the versioned JSON template importer as standard user data.
- **Unit math:** Weights are stored as entered (`lb` or `kg`), normalised internally via `1 lb = 0.45359237 kg`, and auto-calculated back-off weights round to nearest `2.5 lb` or `1.25 kg`.
- **Swift 6 concurrency:** All domain models, DTOs, and repository protocols conform to `Sendable`.

## Review Focus

- **Template edit after logged runs:** Editing a `CycleTemplate`'s reps/RPE/exercises after Run #1 has logged sets must leave Run #1's `LoggedSet` snapshots untouched while updating future unstarted sessions (pinned in Task 5).
- **Top-Set RM back-off math edge cases:** Logging a `top_set_rm` with odd weights (`135 lb × 90% → 122.5 lb`, `100 kg × 87.5% → 87.5 kg`), `0`, or `nil` weight must round accurately without NaN/crash (pinned in Task 3).
- **Mismatched superset set counts & mixed `lb`/`kg` history:** A lettered block pairing 8 sets of Hang Power Clean with 7 sets of 2-DB Drop Box Jump, and comparing Run #1 (`lb`) vs. Run #2 (`kg`), must never index-crash or miscompute normalised volume/e1RM (pinned in Tasks 3 & 5).
- **Malformed or duplicate JSON template import:** Importing an unsupported schema version, missing required field, or duplicate exercise name must return a typed error without partial DB writes and resolve existing bundled exercises without creating duplicates (pinned in Task 6).
- **Flexible training dates & overlapping runs:** Training Day 2 on Thursday in Run #1 and Friday in Run #2—or starting Run #2 while Run #1 is still `active`—must still match previous-run reference by `(cycle_template_id, week_number, day_number, exercise_id)` and increment `run_number` monotonically (pinned in Task 5).

---

## File Structure

```text
Gym_app/
├── .gitignore
├── README.md
├── project.yml
├── Packages/
│   ├── TrainingCore/
│   │   ├── Package.swift
│   │   ├── Sources/TrainingCore/
│   │   │   ├── Models/
│   │   │   │   ├── UserProfile.swift
│   │   │   │   ├── Exercise.swift
│   │   │   │   ├── ProgramTemplates.swift
│   │   │   │   ├── WorkoutLogs.swift
│   │   │   │   ├── VBTModels.swift
│   │   │   │   └── AnalyticsDTOs.swift
│   │   │   └── Services/
│   │   │       ├── WeightMath.swift
│   │   │       ├── BackoffCalculator.swift
│   │   │       ├── SessionInstantiator.swift
│   │   │       └── RunComparisonEngine.swift
│   │   └── Tests/TrainingCoreTests/
│   │       ├── WeightMathTests.swift
│   │       ├── BackoffCalculatorTests.swift
│   │       ├── SessionInstantiatorTests.swift
│   │       └── RunComparisonEngineTests.swift
│   └── Persistence/
│       ├── Package.swift
│       ├── Sources/Persistence/
│       │   ├── Database/
│       │   │   ├── AppDatabase.swift
│       │   │   ├── Migrations.swift
│       │   │   └── Records.swift
│       │   ├── Repositories/
│       │   │   ├── RepositoryProtocols.swift
│       │   │   ├── SQLiteUserRepository.swift
│       │   │   ├── SQLiteExerciseRepository.swift
│       │   │   ├── SQLiteProgramRepository.swift
│       │   │   ├── SQLiteWorkoutRepository.swift
│       │   │   └── SQLiteVBTRecordingRepository.swift
│       │   ├── Seed/
│       │   │   ├── ExerciseSeeder.swift
│       │   │   └── TemplateJSONCodec.swift
│       │   └── Resources/
│       │       ├── seed_exercises.json
│       │       └── sample_gpp_week1.json
│       └── Tests/PersistenceTests/
│           ├── MigrationsTests.swift
│           ├── ProgramAndWorkoutRepositoryTests.swift
│           └── SeedAndImportTests.swift
└── App/
    ├── Sources/
    │   ├── GymApp.swift
    │   ├── AppContainer.swift
    │   ├── Navigation/RootTabView.swift
    │   ├── Settings/SettingsView.swift
    │   ├── Exercises/
    │   │   ├── ExerciseLibraryViewModel.swift
    │   │   ├── ExerciseLibraryView.swift
    │   │   └── CreateExerciseSheet.swift
    │   ├── Programs/
    │   │   ├── ProgramsViewModel.swift
    │   │   ├── ProgramsListView.swift
    │   │   ├── CycleTemplateEditorView.swift
    │   │   └── SessionTemplateEditorView.swift
    │   ├── Train/
    │   │   ├── VBTLauncher.swift
    │   │   ├── ActiveWorkoutViewModel.swift
    │   │   ├── TrainHomeView.swift
    │   │   └── ActiveWorkoutView.swift
    │   └── Progress/
    │       ├── ProgressViewModel.swift
    │       ├── ProgressDashboardView.swift
    │       ├── CycleRunSummaryView.swift
    │       └── ExerciseProgressView.swift
    └── Tests/
        ├── ExerciseLibraryViewModelTests.swift
        ├── ProgramsViewModelTests.swift
        ├── ActiveWorkoutViewModelTests.swift
        └── ProgressViewModelTests.swift
```

---

### Task 1: Initialise Git Repo, Workspace Skeleton & `TrainingCore` Package

**Files:**
- Create: `.gitignore`
- Create: `README.md`
- Create: `Packages/TrainingCore/Package.swift`
- Create: `Packages/TrainingCore/Sources/TrainingCore/TrainingCore.swift`
- Test: `Packages/TrainingCore/Tests/TrainingCoreTests/SmokeTests.swift`

**Interfaces:**
- Produces: `TrainingCore` Swift Package (macOS 14+ / iOS 17+, Swift 6 language mode).

- [ ] **Step 1: Initialise Git repository and create `.gitignore` + `README.md`**

Run `git init -b main` in `/Users/ingnongbualang/Antigravity-Proj/Gym_app`. Create `.gitignore` covering `.build/`, `.swiftpm/`, `DerivedData/`, `*.xcodeproj/xcuserdata/`, `.DS_Store`, `ML/**/.venv/`, `ML/**/runs/`, `ML/**/datasets/`. Create `README.md` documenting the workspace layout, how to run `swift test`, and how to attach a private GitHub remote (`git remote add origin <private-repo-url>`).

- [ ] **Step 2: Create `Packages/TrainingCore/Package.swift` and a failing smoke test**

Configure `swift-tools-version: 6.0`, platforms `[.iOS(.v17), .macOS(.v14)]`, library target `TrainingCore`, and test target `TrainingCoreTests`. Write `SmokeTests.swift`:

```swift
import Testing
@testable import TrainingCore

@Test func packageVersionIsDefined() {
    #expect(TrainingCoreMetadata.schemaVersion == 1)
}
```

- [ ] **Step 3: Run `swift test` to verify it fails**

Run: `swift test --package-path Packages/TrainingCore`
Expected: FAIL with cannot find `TrainingCoreMetadata` in scope.

- [ ] **Step 4: Implement `TrainingCoreMetadata` in `Packages/TrainingCore/Sources/TrainingCore/TrainingCore.swift`**

Define `public enum TrainingCoreMetadata { public static let schemaVersion = 1 }`.

- [ ] **Step 5: Run `swift test` to verify it passes**

Run: `swift test --package-path Packages/TrainingCore`
Expected: PASS (1 test passed).

- [ ] **Step 6: Commit**

```bash
git add .gitignore README.md Packages/TrainingCore docs/superpowers
git commit -m "chore: initialise git workspace, specs, plans, and TrainingCore package"
```

---

### Task 2: Core Domain Models & Weight Math (`TrainingCore`)

**Files:**
- Create: `Packages/TrainingCore/Sources/TrainingCore/Models/UserProfile.swift`
- Create: `Packages/TrainingCore/Sources/TrainingCore/Models/Exercise.swift`
- Create: `Packages/TrainingCore/Sources/TrainingCore/Models/ProgramTemplates.swift`
- Create: `Packages/TrainingCore/Sources/TrainingCore/Models/WorkoutLogs.swift`
- Create: `Packages/TrainingCore/Sources/TrainingCore/Models/VBTModels.swift`
- Create: `Packages/TrainingCore/Sources/TrainingCore/Models/AnalyticsDTOs.swift`
- Create: `Packages/TrainingCore/Sources/TrainingCore/Services/WeightMath.swift`
- Test: `Packages/TrainingCore/Tests/TrainingCoreTests/WeightMathTests.swift`

**Interfaces:**
- Produces:
  - `UserProfile`, `UserRole` (`athlete`, `coach`, `admin`), `WeightUnit` (`lb`, `kg`), `LengthUnit` (`inches` = `"in"`, `centimetres` = `"cm"`)
  - `Exercise`, `ExerciseCategory`, `EquipmentType`, `MovementPattern`, `MetricType`, `VBTMode`, `VBTProfile` (`standardStrength`, `olympicPull`, `jump`, `none`)
  - `Program`, `CycleTemplate`, `SessionTemplate`, `BlockTemplate`, `BlockType`, `ExercisePrescription`, `SetPrescription`, `SetRole` (`warmup`, `build`, `topSetRM`, `backoff`, `hard`, `barOnly`, `bwOnly`, `working`), `RepsScope` (`total`, `each`), `LoadPrescriptionType` (`manual`, `percentTopSet`, `percent1RM`)
  - `CycleRun`, `CycleRunStatus`, `WorkoutSession`, `LoggedSet`
  - `VBTSetRecording`, `VBTRep`, `LimbSide` (`bilateral`, `left`, `right`), `CalibrationMethod`, `TrackingStatus`, `BarPathPoint`
  - `CycleSummaryDTO`, `ExerciseTrendDTO`, `VelocityDeltaSummary`
  - `WeightMath.toKilograms(_ value: Double, unit: WeightUnit) -> Double`
  - `WeightMath.fromKilograms(_ kg: Double, to unit: WeightUnit) -> Double`
  - `WeightMath.roundToGymIncrement(_ value: Double, unit: WeightUnit) -> Double`
  - `WeightMath.estimated1RM(weightKg: Double, reps: Int) -> Double`

- [ ] **Step 1: Write the failing tests in `Packages/TrainingCore/Tests/TrainingCoreTests/WeightMathTests.swift`**

```swift
import Testing
@testable import TrainingCore

@Test func convertsPoundsAndKilogramsAccurately() {
    let kg = WeightMath.toKilograms(225.0, unit: .lb)
    #expect(abs(kg - 102.05828325) < 0.0001)
    let backToLb = WeightMath.fromKilograms(kg, to: .lb)
    #expect(abs(backToLb - 225.0) < 0.0001)
}

@Test func roundsToStandardGymIncrements() {
    #expect(WeightMath.roundToGymIncrement(121.5, unit: .lb) == 122.5)
    #expect(WeightMath.roundToGymIncrement(121.2, unit: .lb) == 120.0)
    #expect(WeightMath.roundToGymIncrement(87.4, unit: .kg) == 87.5)
    #expect(WeightMath.roundToGymIncrement(86.8, unit: .kg) == 86.25)
}

@Test func computesEpleyEstimated1RM() {
    #expect(abs(WeightMath.estimated1RM(weightKg: 100, reps: 1) - 100.0) < 0.001)
    #expect(abs(WeightMath.estimated1RM(weightKg: 100, reps: 5) - 116.6667) < 0.01)
    #expect(WeightMath.estimated1RM(weightKg: 100, reps: 0) == 0.0)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --package-path Packages/TrainingCore`
Expected: FAIL with missing `WeightMath` and `WeightUnit`.

- [ ] **Step 3: Implement all domain models and `WeightMath`**

Implement all `Sendable, Codable, Equatable, Identifiable` structs/enums matching every field in Spec §6.1 (including `id: UUID`, `createdAt: Date`, `updatedAt: Date`, `deletedAt: Date?`, `ownerUserId: UUID` on user-owned roots). Implement `WeightMath` using `1 lb = 0.45359237 kg`, gym increments `2.5` for `.lb` and `1.25` for `.kg`, and Epley `weightKg * (1 + Double(reps) / 30.0)` for `reps > 1` (returning `weightKg` when `reps == 1` and `0` when `reps <= 0` or `weightKg <= 0`).

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --package-path Packages/TrainingCore`
Expected: PASS (all tests in `TrainingCoreTests` pass with zero Swift 6 concurrency warnings).

- [ ] **Step 5: Commit**

```bash
git add Packages/TrainingCore
git commit -m "feat(core): add sync-ready domain models and WeightMath"
```

---

### Task 3: Training Calculations Engine (`BackoffCalculator`, `SessionInstantiator`, `RunComparisonEngine`)

**Files:**
- Create: `Packages/TrainingCore/Sources/TrainingCore/Services/BackoffCalculator.swift`
- Create: `Packages/TrainingCore/Sources/TrainingCore/Services/SessionInstantiator.swift`
- Create: `Packages/TrainingCore/Sources/TrainingCore/Services/RunComparisonEngine.swift`
- Test: `Packages/TrainingCore/Tests/TrainingCoreTests/BackoffCalculatorTests.swift`
- Test: `Packages/TrainingCore/Tests/TrainingCoreTests/SessionInstantiatorTests.swift`
- Test: `Packages/TrainingCore/Tests/TrainingCoreTests/RunComparisonEngineTests.swift`

**Interfaces:**
- Consumes: Task 2 models + `WeightMath`.
- Produces:
  - `BackoffCalculator.suggestedWeight(for prescription: SetPrescription, topSetWeight: Double?, topSetUnit: WeightUnit, estimated1RMKg: Double?, targetUnit: WeightUnit) -> Double?`
  - `SessionInstantiator.instantiate(sessionTemplate: SessionTemplate, blocks: [BlockWithExercises], cycleRunId: UUID?, ownerUserId: UUID, performedAt: Date, defaultUnit: WeightUnit) -> (WorkoutSession, [LoggedSet])`
  - `RunComparisonEngine.sessionVolumeKg(sets: [LoggedSet]) -> Double`
  - `RunComparisonEngine.velocityAtLoadDelta(current: [(weightKg: Double, meanVelocityMps: Double)], previous: [(weightKg: Double, meanVelocityMps: Double)], targetLoadKg: Double, toleranceFraction: Double) -> VelocityDeltaSummary?`
  - `RunComparisonEngine.asymmetryPercentage(leftMeanMps: Double, rightMeanMps: Double) -> Double`

- [ ] **Step 1: Write the failing tests covering Review Focus #2 and #3**

In `BackoffCalculatorTests.swift`:
```swift
@Test func calculatesTopSetBackoffWithRoundingAndHandlesNilOrZero() {
    let backoff90 = SetPrescription.fixture(role: .backoff, loadType: .percentTopSet, loadPercentage: 90.0)
    #expect(BackoffCalculator.suggestedWeight(for: backoff90, topSetWeight: 135.0, topSetUnit: .lb, estimated1RMKg: nil, targetUnit: .lb) == 122.5)
    #expect(BackoffCalculator.suggestedWeight(for: backoff90, topSetWeight: 225.0, topSetUnit: .lb, estimated1RMKg: nil, targetUnit: .lb) == 202.5)
    #expect(BackoffCalculator.suggestedWeight(for: backoff90, topSetWeight: nil, topSetUnit: .lb, estimated1RMKg: nil, targetUnit: .lb) == nil)
    #expect(BackoffCalculator.suggestedWeight(for: backoff90, topSetWeight: 0.0, topSetUnit: .lb, estimated1RMKg: nil, targetUnit: .lb) == nil)

    let backoff875 = SetPrescription.fixture(role: .backoff, loadType: .percentTopSet, loadPercentage: 87.5)
    #expect(BackoffCalculator.suggestedWeight(for: backoff875, topSetWeight: 100.0, topSetUnit: .kg, estimated1RMKg: nil, targetUnit: .kg) == 87.5)
}
```
In `SessionInstantiatorTests.swift`:
```swift
@Test func instantiatesSupersetWithMismatchedSetCounts() {
    // Block E: 8 sets Hang Power Clean + 7 sets 2-DB Drop Box Jump
    let (session, loggedSets) = SessionInstantiator.instantiate(
        sessionTemplate: .fixture(title: "Day 2", weekNumber: 1, dayNumber: 2),
        blocks: [.fixtureBlockE_8CleanAnd7Jump()],
        cycleRunId: UUID(), ownerUserId: UUID(), performedAt: .now, defaultUnit: .lb
    )
    #expect(session.titleSnapshot == "Day 2")
    #expect(loggedSets.count == 15)
    #expect(loggedSets.filter { $0.blockLabel == "E" && $0.exerciseOrder == 0 }.count == 8)
    #expect(loggedSets.filter { $0.blockLabel == "E" && $0.exerciseOrder == 1 }.count == 7)
}
```
In `RunComparisonEngineTests.swift`:
```swift
@Test func computesNormalizedVolumeAcrossMixedUnitsAndPerHandLoads() {
    let sets = [
        LoggedSet.fixture(weightValue: 100, unit: .lb, isPerHand: false, reps: 5, repsScope: .total, isCompleted: true),
        LoggedSet.fixture(weightValue: 20, unit: .kg, isPerHand: true, reps: 5, repsScope: .total, isCompleted: true),
        LoggedSet.fixture(weightValue: 20, unit: .kg, isPerHand: false, reps: 5, repsScope: .each, isCompleted: true)
    ]
    // 100 lb * 5 = 226.7962 kg; 2-DB 20 kg/hand * 2 * 5 = 200 kg; single-arm 20 kg * 5 each * 2 = 200 kg
    let vol = RunComparisonEngine.sessionVolumeKg(sets: sets)
    #expect(abs(vol - 626.7962) < 0.01)
}

@Test func computesVelocityDeltaAtComparableLoadWithPlainEnglishSummary() {
    let delta = RunComparisonEngine.velocityAtLoadDelta(
        current: [(weightKg: 43.09, meanVelocityMps: 1.11)],
        previous: [(weightKg: 43.09, meanVelocityMps: 1.02)],
        targetLoadKg: 43.09, toleranceFraction: 0.05
    )
    #expect(delta != nil)
    #expect(abs((delta?.deltaMps ?? 0) - 0.09) < 0.001)
    #expect(delta?.summaryText.contains("+0.09 m/s") == true)
}

@Test func computesLeftRightAsymmetryPercentage() {
    let asym = RunComparisonEngine.asymmetryPercentage(leftMeanMps: 0.72, rightMeanMps: 0.80)
    #expect(abs(asym - 10.0) < 0.01)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --package-path Packages/TrainingCore`
Expected: FAIL with missing services.

- [ ] **Step 3: Implement `BackoffCalculator`, `SessionInstantiator`, and `RunComparisonEngine`**

Pin exact rules:
- `BackoffCalculator`: returns `nil` if percentage `<= 0` or source weight is `nil`/`<= 0`; converts source weight to `targetUnit`, multiplies by `loadPercentage / 100.0`, and applies `WeightMath.roundToGymIncrement`.
- `SessionInstantiator`: creates one `LoggedSet` per `SetPrescription` across all ordered blocks and exercises, setting `isPerHand = (exercise.equipmentType == .dumbbellPair)`, copying `blockLabel`, `exerciseOrder`, `setNumber`, `setRole`, `repsScope`, and setting `isCompleted = false`.
- `RunComparisonEngine.sessionVolumeKg`: sums only `isCompleted == true` sets; converts `weightValue` to `kg`, multiplies by `2` if `isPerHand == true`, multiplies by `repsCompleted` (and by `2` if `repsScope == .each` and `!isPerHand`, avoiding double-multiplying 2-DB bilateral sets).
- `RunComparisonEngine.velocityAtLoadDelta`: filters both `current` and `previous` to loads within `targetLoadKg * (1 ± toleranceFraction)`, averages velocities, computes `deltaMps` and `percentChange`, formats plain-English `summaryText` (e.g., `"+0.09 m/s (+8.8%) faster"`).
- `RunComparisonEngine.asymmetryPercentage`: `abs(left - right) / max(left, right) * 100.0` (returns `0` if `max <= 0`).

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --package-path Packages/TrainingCore`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/TrainingCore
git commit -m "feat(core): add BackoffCalculator, SessionInstantiator, and RunComparisonEngine"
```

---

### Task 4: `Persistence` Package — GRDB SQLite Schema & Versioned Migrations

**Files:**
- Create: `Packages/Persistence/Package.swift`
- Create: `Packages/Persistence/Sources/Persistence/Database/AppDatabase.swift`
- Create: `Packages/Persistence/Sources/Persistence/Database/Migrations.swift`
- Create: `Packages/Persistence/Sources/Persistence/Database/Records.swift`
- Test: `Packages/Persistence/Tests/PersistenceTests/MigrationsTests.swift`

**Interfaces:**
- Consumes: `TrainingCore`, `GRDB` (`https://github.com/groue/GRDB.swift.git`, `from: "7.0.0"`).
- Produces:
  - `AppDatabase.makeEmptyInMemory() throws -> AppDatabase`
  - `AppDatabase.openOnDisk(at url: URL) throws -> AppDatabase`
  - `DatabaseMigrations.register(in migrator: inout DatabaseMigrator)`
  - GRDB `FetchableRecord & PersistableRecord` mappings for all 13 tables in Spec §6.1.

- [ ] **Step 1: Create `Packages/Persistence/Package.swift` and failing migration test**

In `MigrationsTests.swift`:
```swift
import Testing
import GRDB
@testable import Persistence

@Test func initialMigrationCreatesAllThirteenTablesWithSyncColumns() throws {
    let db = try AppDatabase.makeEmptyInMemory()
    let tables = try db.dbWriter.read { db in
        try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name != 'grdb_migrations'")
    }
    let expected: Set<String> = [
        "users", "exercises", "programs", "cycle_templates", "session_templates",
        "block_templates", "exercise_prescriptions", "set_prescriptions",
        "cycle_runs", "workout_sessions", "logged_sets", "vbt_set_recordings", "vbt_reps"
    ]
    #expect(Set(tables) == expected)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --package-path Packages/Persistence`
Expected: FAIL with missing `AppDatabase`.

- [ ] **Step 3: Implement `AppDatabase`, `Migrations` (`v1_initial`), and GRDB record structs**

Enable SQLite foreign keys (`PRAGMA foreign_keys = ON`) and WAL mode for on-disk databases. Create all 13 tables with exact column names from Spec §6.1, including `id`, `created_at`, `updated_at`, `deleted_at`, and indexes on `session_templates(cycle_template_id, week_number, day_number)`, `logged_sets(workout_session_id, exercise_id)`, and `vbt_set_recordings(logged_set_id, limb_side)`.

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --package-path Packages/Persistence`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/Persistence
git commit -m "feat(persistence): add GRDB SQLite database and v1 sync-ready schema"
```

---

### Task 5: Repository Protocols & SQLite Implementations (`Persistence`)

**Files:**
- Create: `Packages/Persistence/Sources/Persistence/Repositories/RepositoryProtocols.swift`
- Create: `Packages/Persistence/Sources/Persistence/Repositories/SQLiteUserRepository.swift`
- Create: `Packages/Persistence/Sources/Persistence/Repositories/SQLiteExerciseRepository.swift`
- Create: `Packages/Persistence/Sources/Persistence/Repositories/SQLiteProgramRepository.swift`
- Create: `Packages/Persistence/Sources/Persistence/Repositories/SQLiteWorkoutRepository.swift`
- Create: `Packages/Persistence/Sources/Persistence/Repositories/SQLiteVBTRecordingRepository.swift`
- Test: `Packages/Persistence/Tests/PersistenceTests/ProgramAndWorkoutRepositoryTests.swift`

**Interfaces:**
- Consumes: `TrainingCore`, `AppDatabase`, `Records`.
- Produces:
  - `UserRepository`: `fetchDefaultUser() async throws -> UserProfile`, `save(_ user: UserProfile) async throws`
  - `ExerciseRepository`: `fetchAll(search: String?, category: ExerciseCategory?, equipment: EquipmentType?, vbtOnly: Bool) async throws -> [Exercise]`, `save(_ exercise: Exercise) async throws`, `findByName(_ name: String) async throws -> Exercise?`
  - `ProgramRepository`: `fetchCycleTemplates() async throws -> [CycleTemplate]`, `fetchFullSessionTemplate(id: UUID) async throws -> FullSessionTemplate?`, `saveCycleTemplate(_ bundle: FullCycleTemplate) async throws`, `duplicateWeek(cycleTemplateId: UUID, sourceWeek: Int, targetWeek: Int) async throws`
  - `WorkoutRepository`: `startCycleRun(cycleTemplateId: UUID, ownerUserId: UUID) async throws -> CycleRun`, `fetchActiveCycleRuns() async throws -> [CycleRun]`, `startWorkoutSession(from sessionTemplateId: UUID?, cycleRunId: UUID?, ownerUserId: UUID) async throws -> WorkoutSessionDetail`, `saveLoggedSet(_ set: LoggedSet) async throws`, `completeWorkoutSession(id: UUID) async throws`, `previousRunSets(cycleTemplateId: UUID?, weekNumber: Int?, dayNumber: Int?, exerciseId: UUID, beforeRunNumber: Int?) async throws -> [LoggedSet]`, `fetchExerciseHistory(exerciseId: UUID) async throws -> [ExerciseSessionHistory]`
  - `VBTRecordingRepository`: `saveRecording(_ recording: VBTSetRecording, reps: [VBTRep]) async throws`, `toggleRepExcluded(repId: UUID, isExcluded: Bool) async throws -> VBTSetRecording`, `setKeepVideoForever(recordingId: UUID, keep: Bool) async throws`, `fetchRecordings(for loggedSetId: UUID) async throws -> [VBTSetRecordingWithReps]`, `fetchUnstarredRecordingsWithVideoOrderedOldestFirst() async throws -> [VBTSetRecording]`, `markVideoPruned(recordingId: UUID, prunedAt: Date) async throws`

- [ ] **Step 1: Write failing repository tests covering Review Focus #1, #3, and #5**

In `ProgramAndWorkoutRepositoryTests.swift`:
```swift
@Test func editingTemplateNeverMutatesCompletedRunHistory() async throws {
    // Seed 1-week cycle, start Run #1, log Set 1 = 185 lb x 5, complete session.
    // Edit template prescription to 8 reps.
    // Assert Run #1 logged set still has repsCompleted == 5 and weightValue == 185.
    // Start Run #2 and assert newly instantiated session gets targetReps == 8.
}

@Test func startingRunTwoWhileRunOneActiveIncrementsMonotonicallyAndMatchesAcrossDates() async throws {
    // Run #1 Day 2 logged on Thursday; start Run #2 while Run #1 is still .active.
    // Assert run2.runNumber == 2.
    // Query previousRunSets for (templateId, week: 1, day: 2, exerciseId, beforeRunNumber: 2).
    // Assert it returns Run #1's Day 2 sets regardless of performedAt weekday.
}

@Test func togglingRepExcludedRecomputesRecordingVelocityLossAndMean() async throws {
    // Save recording with 3 reps: 0.40 m/s (unrack), 0.90 m/s, 0.81 m/s.
    // Toggle rep 1 isExcluded = true.
    // Assert updated recording has meanVelocityMps == 0.855, peakVelocityMps == 0.90, velocityLossPct == 10.0.
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --package-path Packages/Persistence`
Expected: FAIL with missing repositories.

- [ ] **Step 3: Implement all 5 repository protocols and SQLite implementations**

Ensure all reads exclude `deleted_at IS NOT NULL`, all writes update `updated_at`, `startCycleRun` computes `MAX(run_number) + 1` inside a single write transaction, and `previousRunSets` matches `(cycle_template_id, week_number, day_number, exercise_id)` with `run_number < beforeRunNumber` (falling back to most recent completed session for `exercise_id` when none exists).

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --package-path Packages/Persistence`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/Persistence
git commit -m "feat(persistence): implement sync-ready SQLite repositories and run-matching queries"
```

---

### Task 6: Curated Exercise Library Seed & Versioned JSON Template Importer/Exporter (`Persistence`)

**Files:**
- Create: `Packages/Persistence/Sources/Persistence/Resources/seed_exercises.json`
- Create: `Packages/Persistence/Sources/Persistence/Resources/sample_gpp_week1.json`
- Create: `Packages/Persistence/Sources/Persistence/Seed/ExerciseSeeder.swift`
- Create: `Packages/Persistence/Sources/Persistence/Seed/TemplateJSONCodec.swift`
- Test: `Packages/Persistence/Tests/PersistenceTests/SeedAndImportTests.swift`

**Interfaces:**
- Consumes: `ExerciseRepository`, `ProgramRepository`.
- Produces:
  - `ExerciseSeeder.seedBundledExercisesIfNeeded(into repo: ExerciseRepository) async throws -> Int`
  - `TemplateJSONCodec.exportCycle(_ cycle: FullCycleTemplate) throws -> Data`
  - `TemplateJSONCodec.importCycle(from data: Data, ownerUserId: UUID, exerciseRepo: ExerciseRepository, programRepo: ProgramRepository) async throws -> CycleTemplate`
  - `TemplateImportError` (`unsupportedSchemaVersion(Int)`, `missingRequiredField(String)`, `invalidJSON(String)`)

- [ ] **Step 1: Write failing tests covering Review Focus #4**

In `SeedAndImportTests.swift`:
```swift
@Test func seederLoadsBundledExercisesIdempotentlyAndTagsVBTProfiles() async throws {
    let firstCount = try await ExerciseSeeder.seedBundledExercisesIfNeeded(into: exerciseRepo)
    let secondCount = try await ExerciseSeeder.seedBundledExercisesIfNeeded(into: exerciseRepo)
    #expect(firstCount >= 120)
    #expect(secondCount == 0)
    let clean = try await exerciseRepo.findByName("Hang Power Clean")
    #expect(clean?.vbtProfile == .olympicPull)
    let foamRoll = try await exerciseRepo.findByName("Foam Roll")
    #expect(foamRoll?.defaultVbtMode == .none)
}

@Test func importsSampleGPPWeek1WithoutDuplicatingBundledExercises() async throws {
    _ = try await ExerciseSeeder.seedBundledExercisesIfNeeded(into: exerciseRepo)
    let beforeCount = try await exerciseRepo.fetchAll(search: nil, category: nil, equipment: nil, vbtOnly: false).count
    let data = try TemplateJSONCodec.loadBundledGPPWeek1Data()
    let cycle = try await TemplateJSONCodec.importCycle(from: data, ownerUserId: userId, exerciseRepo: exerciseRepo, programRepo: programRepo)
    let afterCount = try await exerciseRepo.fetchAll(search: nil, category: nil, equipment: nil, vbtOnly: false).count
    #expect(cycle.daysPerWeek == 3)
    #expect(afterCount == beforeCount)
}

@Test func rejectsUnsupportedSchemaVersionCleanlyWithoutPartialWrites() async throws {
    let badJSON = Data(#"{"schemaVersion": 99, "name": "Bad"}"#.utf8)
    await #expect(throws: TemplateImportError.unsupportedSchemaVersion(99)) {
        _ = try await TemplateJSONCodec.importCycle(from: badJSON, ownerUserId: userId, exerciseRepo: exerciseRepo, programRepo: programRepo)
    }
    let cycles = try await programRepo.fetchCycleTemplates()
    #expect(cycles.isEmpty)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --package-path Packages/Persistence`
Expected: FAIL with missing `ExerciseSeeder` and `TemplateJSONCodec`.

- [ ] **Step 3: Author `seed_exercises.json` (~130 exercises), `sample_gpp_week1.json`, `ExerciseSeeder`, and `TemplateJSONCodec`**

Include every exercise from the user's GPP Week 1 Day 1–3 plus major bilateral/unilateral barbell, dumbbell, plate, kettlebell, cable, machine, plyometric, isometric, and mobility movements—tagged with sports-science `default_vbt_mode` and `vbt_profile` (`standard_strength`, `olympic_pull`, `jump`, or `none`). Ensure `TemplateJSONCodec.importCycle` validates `schemaVersion == 1`, resolves exercises case-insensitively before creating missing custom exercises, and saves the entire `FullCycleTemplate` atomically. Add `.process("Resources")` to `Packages/Persistence/Package.swift`.

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --package-path Packages/Persistence`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Packages/Persistence
git commit -m "feat(persistence): bundle 130+ S&C exercises and versioned JSON cycle importer"
```

---

### Task 7: Universal iOS/iPadOS App Target & Dependency Injection Shell (`App/`)

**Files:**
- Create: `project.yml`
- Create: `App/Sources/GymApp.swift`
- Create: `App/Sources/AppContainer.swift`
- Create: `App/Sources/Navigation/RootTabView.swift`
- Create: `App/Sources/Settings/SettingsView.swift`
- Create: `App/Sources/Train/VBTLauncher.swift`

**Interfaces:**
- Consumes: `TrainingCore`, `Persistence`.
- Produces:
  - `AppContainer` (`@MainActor @Observable`, holds `AppDatabase`, all 5 repositories, `vbtLauncher: any VBTLauncher`).
  - `VBTLauncher` protocol (`makeCameraView(for set: LoggedSet, exercise: Exercise, onSaved: @escaping (VBTSetRecording) -> Void) -> AnyView`) with a Plan-1 `PlaceholderVBTLauncher` swapped cleanly in Plan 2.
  - `RootTabView` (tabs: `Train`, `Programs`, `Exercises`, `Progress`, plus `Settings` toolbar sheet for `lb/kg`, `height_cm`, and video storage cap/retention days).

- [ ] **Step 1: Ensure `xcodegen` is installed and create `project.yml`**

Run `which xcodegen || brew install xcodegen`. Create `project.yml` defining universal iPhone/iPad app target `GymApp` (`deploymentTarget: iOS: "17.0"`), unit test target `GymAppTests`, and local package links to `Packages/TrainingCore` and `Packages/Persistence`.

- [ ] **Step 2: Implement `AppContainer`, `VBTLauncher`, `RootTabView`, `SettingsView`, and `GymApp`**

On app launch, open `AppDatabase` in `Application Support/GymApp/gym.sqlite`, ensure a default `UserProfile` exists, and run `ExerciseSeeder.seedBundledExercisesIfNeeded`.

- [ ] **Step 3: Generate Xcode project and verify clean simulator build**

Run: `xcodegen generate && xcodebuild -project GymApp.xcodeproj -scheme GymApp -destination 'generic/platform=iOS Simulator' build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Commit**

```bash
git add project.yml App/Sources
git commit -m "feat(app): scaffold universal iOS/iPadOS SwiftUI shell and DI container"
```

---

### Task 8: Exercise Library & Custom Exercise Creation UI (`App/`)

**Files:**
- Create: `App/Sources/Exercises/ExerciseLibraryViewModel.swift`
- Create: `App/Sources/Exercises/ExerciseLibraryView.swift`
- Create: `App/Sources/Exercises/CreateExerciseSheet.swift`
- Test: `App/Tests/ExerciseLibraryViewModelTests.swift`

**Interfaces:**
- Consumes: `ExerciseRepository`.
- Produces: `ExerciseLibraryViewModel`, `ExerciseLibraryView`, `CreateExerciseSheet` (reusable as a picker sheet inside the Program Builder and Active Workout Logger).

- [ ] **Step 1: Write failing ViewModel tests in `App/Tests/ExerciseLibraryViewModelTests.swift`**

Test searching `"Clean"` filters to Olympic cleans, toggling `vbtOnly = true` hides `Foam Roll`, and calling `createCustomExercise(...)` persists and reloads the new exercise in the list.

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodebuild test -project GymApp.xcodeproj -scheme GymApp -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:GymAppTests/ExerciseLibraryViewModelTests` *(substitute installed simulator name from `xcrun simctl list devices available` if needed)*.
Expected: FAIL with missing `ExerciseLibraryViewModel`.

- [ ] **Step 3: Implement `ExerciseLibraryViewModel`, `ExerciseLibraryView`, and `CreateExerciseSheet`**

Follow Apple HIG (`NavigationStack`, `.searchable`, filter chips for category/equipment/VBT-eligible, clean badges showing equipment + VBT profile).

- [ ] **Step 4: Run tests to verify pass**

Run the same `xcodebuild test` command.
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add App/Sources/Exercises App/Tests/ExerciseLibraryViewModelTests.swift
git commit -m "feat(app): add searchable exercise library and custom exercise creation"
```

---

### Task 9: Full Visual Multi-Week Program/Cycle Builder & JSON Import/Export (`App/`)

**Files:**
- Create: `App/Sources/Programs/ProgramsViewModel.swift`
- Create: `App/Sources/Programs/ProgramsListView.swift`
- Create: `App/Sources/Programs/CycleTemplateEditorView.swift`
- Create: `App/Sources/Programs/SessionTemplateEditorView.swift`
- Test: `App/Tests/ProgramsViewModelTests.swift`

**Interfaces:**
- Consumes: `ProgramRepository`, `ExerciseRepository`, `WorkoutRepository`, `TemplateJSONCodec`.
- Produces: Complete visual authoring for Programs, Multi-Week Cycles (including "Duplicate Week" and "Start New Run"), Standalone Custom Sessions, Lettered Blocks (`A`..`Z`, straight/superset/circuit), and Per-Set Prescriptions (`warmup`, `build`, `topSetRM`, `backoff`, `percentTopSet`, `percent1RM`, `RPE`, `AMRAP`, `reps/duration/range`, `each/total`, `tempo`, `cues`, `loadHint`), plus `.fileImporter`/`.fileExporter` JSON import/export and a one-tap "Load Sample GPP Week 1" helper in Settings/Import.

- [ ] **Step 1: Write failing ViewModel tests in `App/Tests/ProgramsViewModelTests.swift`**

Test creating a 3-week cycle, duplicating Week 1 → Week 2, adding a lettered superset block with mismatched set counts (8 sets + 7 sets), configuring a `2RM` + `90%` back-off prescription, exporting to JSON and re-importing cleanly, and starting a `CycleRun`.

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodebuild test ... -only-testing:GymAppTests/ProgramsViewModelTests`
Expected: FAIL.

- [ ] **Step 3: Implement `ProgramsViewModel`, `ProgramsListView`, `CycleTemplateEditorView`, and `SessionTemplateEditorView`**

Use adaptive layout (`NavigationSplitView` / multi-column friendly on iPad Pro M2, stacked `NavigationStack` on iPhone 11).

- [ ] **Step 4: Run tests to verify pass**

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add App/Sources/Programs App/Tests/ProgramsViewModelTests.swift
git commit -m "feat(app): add full visual multi-week cycle builder and JSON import/export"
```

---

### Task 10: Active Workout Logger & Cycle Run Execution (`App/`)

**Files:**
- Create: `App/Sources/Train/ActiveWorkoutViewModel.swift`
- Create: `App/Sources/Train/TrainHomeView.swift`
- Create: `App/Sources/Train/ActiveWorkoutView.swift`
- Test: `App/Tests/ActiveWorkoutViewModelTests.swift`

**Interfaces:**
- Consumes: `WorkoutRepository`, `ProgramRepository`, `UserRepository`, `BackoffCalculator`, `VBTLauncher`.
- Produces: `TrainHomeView` (active `CycleRun` progress, next Week/Day launch, freestyle/standalone session launch) and `ActiveWorkoutView` (lettered block cards, inline `Prev (C1)` ghost rows, ≤ 2-tap set check-off, live `top_set_rm` → `percent_top_set` back-off auto-fill, built-in hold/rest timer, optional box-jump height input (`heightValue` / `heightUnit`), quick **"Skip exercise with reason"** action e.g. `"Knee pain"` that marks the exercise's uncompleted sets skipped with the reason in `notes`, `[🎥 Track Speed]` launcher shown prominently when `exercise.defaultVbtMode != .none` and in overflow menu otherwise).

- [ ] **Step 1: Write failing ViewModel tests in `App/Tests/ActiveWorkoutViewModelTests.swift`**

Test:
1. Loading Run #2 Day 2 binds Run #1 Day 2 previous-run reference strings per set.
2. Logging Set 4 (`topSetRM`) at `225 lb` auto-fills Set 5 & 6 (`backoff`, `90%` of top set) with `202.5 lb`.
3. Tapping complete on a set persists immediately to SQLite (offline-safe, zero unsaved-buffer loss).

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodebuild test ... -only-testing:GymAppTests/ActiveWorkoutViewModelTests`
Expected: FAIL.

- [ ] **Step 3: Implement `ActiveWorkoutViewModel`, `TrainHomeView`, and `ActiveWorkoutView`**

Design gym-floor ergonomics: large tap targets (≥ 44pt), numeric keypad with quick `±2.5` / `±5` stepper, haptic feedback on set completion and timer finish, zero clutter.

- [ ] **Step 4: Run tests to verify pass**

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add App/Sources/Train App/Tests/ActiveWorkoutViewModelTests.swift
git commit -m "feat(app): add active workout logger with cycle comparison and back-off auto-calc"
```

---

### Task 11: Progress Charts, Cycle Run Summary & Plan 1 Full Verification (`App/`)

**Files:**
- Create: `App/Sources/Progress/ProgressViewModel.swift`
- Create: `App/Sources/Progress/ProgressDashboardView.swift`
- Create: `App/Sources/Progress/CycleRunSummaryView.swift`
- Create: `App/Sources/Progress/ExerciseProgressView.swift`
- Test: `App/Tests/ProgressViewModelTests.swift`

**Interfaces:**
- Consumes: `WorkoutRepository`, `ProgramRepository`, `RunComparisonEngine`.
- Produces: `ProgressDashboardView`, `CycleRunSummaryView` (run completion %, total sessions, heaviest load / best 2RM / 3RM / 5RM PRs), and `ExerciseProgressView` (Swift Charts: Top Weight / e1RM overlay across Cycle Runs, Session Volume, plus clean section slots ready for Plan 2's Velocity-at-Load & L/R Asymmetry charts).

- [ ] **Step 1: Write failing ViewModel tests in `App/Tests/ProgressViewModelTests.swift`**

Test computing `CycleSummaryDTO` across a multi-session run and grouping `ExerciseProgressView` series by `runNumber` with mixed `lb`/`kg` logs normalised to the user's preferred display unit.

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodebuild test ... -only-testing:GymAppTests/ProgressViewModelTests`
Expected: FAIL.

- [ ] **Step 3: Implement `ProgressViewModel`, `ProgressDashboardView`, `CycleRunSummaryView`, and `ExerciseProgressView`**

Use Swift Charts (`LineMark`, `PointMark`, `BarMark`) with interactive selection callouts and run-filter pills.

- [ ] **Step 4: Run complete Plan 1 verification suite**

Run:
```bash
swift test --package-path Packages/TrainingCore
swift test --package-path Packages/Persistence
xcodebuild test -project GymApp.xcodeproj -scheme GymApp -destination 'platform=iOS Simulator,name=iPhone 16'
```
Expected: All unit & ViewModel tests PASS with zero errors.

- [ ] **Step 5: Commit**

```bash
git add App/Sources/Progress App/Tests/ProgressViewModelTests.swift
git commit -m "feat(app): add progress charts and cycle run summary completing Plan 1"
```
