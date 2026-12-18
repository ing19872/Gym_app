---
name: apple-multiplatform-design
description: Multiplatform Apple (iOS, iPadOS, macOS) SwiftUI design system from DESIGN.md (Bevel + Strong aesthetic) covering surface tokens, semantic metric colours, SF Pro typography, 8pt spacing, motion, required UI states, and accessibility.
---

# DESIGN.md — Multiplatform Health & Gym App (Bevel + Strong Aesthetic)

## 1. Design Direction & Visual Reference
Blend two proven benchmarks into one cohesive SwiftUI system:
- **Bevel (Overview, Recovery, Metrics, Insights):** Calm, airy hierarchy, frosted/elevated cards, large crisp hero metrics, subtle color-coded rings/gauges, clean Swift Charts, zero visual clutter.
- **Strong (Active Workout, Logging, Timers):** High-contrast legibility, minimal chrome, instant tap targets, rapid set/rep/weight entry, crisp numeric alignment, distraction-free session focus.

### Core Principle
- **Quiet chrome, vivid data.** Keep backgrounds and surfaces neutral and monochrome. Reserve saturated color strictly for **metrics, progress rings, charts, PR badges, and the primary action button**.
- **Share behavior, adapt shells.** Keep models, `@Observable` stores, and leaf components shared across iOS, iPadOS, and macOS; specialize navigation and input ergonomics at the shell layer.

## 2. Architecture & State Rules
- **Tech Stack:** SwiftUI, `@Observable`, Swift Charts, Swift Concurrency (`async`/`await`).
- **Platform Separation:**
  - Keep `#if os(iOS)` / `#if os(macOS)` out of small leaf views whenever possible.
  - Put platform adaptation inside navigation shells, toolbars, context menus, and keyboard/input handlers.
- **Design Tokens:** Define surface, radius, spacing, and semantic metric tokens in one shared `Theme.swift` (and/or Asset Catalog) so every view updates together.

## 3. Navigation & Ergonomics by Platform
- **iOS (Compact — Gym Floor First):**
  - `TabView` (max 4–5 tabs: e.g., Today, Workouts, History, Profile/Settings) + `NavigationStack`.
  - Keep active-workout controls within one-handed thumb reach.
  - Minimum tap target: `44x44 pt` (prefer `48–52 pt` height for primary workout CTAs and set-check buttons).
  - Support swipe-to-delete / swipe-to-duplicate on sets and list rows.
- **iPadOS (Regular / Split View — Dashboard & Planning):**
  - `NavigationSplitView` (2 or 3 columns) collapsing gracefully in Slide Over / narrow Split View.
  - Pair a persistent workout/metric list with a spacious detail canvas displaying Swift Charts and historical logs side by side.
- **macOS (Desktop — Analysis & Programming):**
  - `NavigationSplitView` sidebar + toolbar actions + optional `.inspector(isPresented:)` for exercise metadata, notes, or volume targets.
  - Support `.contextMenu`, hover feedback, `.keyboardShortcut(...)` (e.g., `Cmd+N` new workout, `Space` timer toggle), menu bar `Commands`, and a native `Settings` scene.

## 4. Visual System & Tokens

### Surface Hierarchy (Avoid Heavy 1px Borders)
Define 3 distinct elevation layers using semantic/Asset Catalog colors that adapt cleanly to Light Mode and Dark Mode:
- **`surfaceBase`:** Primary canvas background (deep charcoal/near-black in Dark Mode; soft off-white grouped background in Light Mode).
- **`surfaceCard`:** Elevated rounded containers (`18–20 pt` corner radius) for metrics, charts, and exercise blocks. Subtle tonal shift or `.regularMaterial` instead of harsh solid borders.
- **`surfaceElevated`:** Inner chips, input wells, set-row highlights, and floating timers (`12 pt` corner radius).
- **Optional subtle hairline:** At most `0.5 pt` at `~6–10%` opacity only when needed for separation in Dark Mode.

### Semantic Color Palette
- **Neutrals:** `Color.primary` for hero values/titles, `Color.secondary` for units/labels/metadata, `surfaceBase`/`surfaceCard` for layout depth.
- **Accent Color (`AccentColor`):** Single primary brand tint for active tab, links, and primary CTAs.
- **Metric Status Colors (Use Sparingly):**
  - **Optimal / Complete / PR:** Vibrant green/teal.
  - **Moderate / In Progress:** Warm amber/orange.
  - **Strain / High Intensity / Alert:** Coral/red.
  - **Recovery / Sleep / Calm:** Cool indigo/blue.

### Typography
- Use **SF Pro** with Dynamic Type styles (`.largeTitle`, `.title`, `.title2`, `.headline`, `.body`, `.subheadline`, `.caption`).
- **Hero Metrics (Bevel style):** Bold/semibold rounded or default display numbers paired with smaller muted units directly adjacent or stacked below.
- **Tabular Numbers (Strong style):** Apply `.monospacedDigit()` to **every** weight, rep count, timer, distance, pace, heart rate, and set number so columns never jitter during updates.

### Icons
- Use **SF Symbols** exclusively for UI chrome, matching text weight and optical scale.
- Prefer `.hierarchical` rendering for subtle status icons.

## 5. Layout Blueprints by Screen Type

### A. Overview / Today Dashboard (Bevel-Inspired)
1. **Top Hero Block:** Compact date/greeting header + 1–2 prominent circular gauges/rings or hero scores with a 1-line status summary.
2. **2-Column Metric Grid:** Equal-height `surfaceCard` tiles (`12–16 pt` grid gap) showing key stats (value + unit + tiny delta badge or sparkline).
3. **Chart / Trend Card:** Full-width `surfaceCard` with a clean Swift Chart (`LineMark` / `AreaMark` / `BarMark`), subtle gradient fill, minimal gridlines, and time-range segmented picker (`7D`, `30D`, `90D`).
4. **Recent Activity List:** Airy rows with SF Symbol badge, title, concise metadata, and subtle trailing chevron.

### B. Active Workout / Logging Screen (Strong-Inspired)
1. **Sticky Top Bar:** Elapsed timer (`.monospacedDigit()`), compact rest-timer pill, and crisp **Finish** CTA.
2. **Exercise Block (`surfaceCard`):** Exercise title, brief previous-session reference, and aligned column headers (`SET | PREV | WEIGHT | REPS | ✓`).
3. **High-Contrast Set Rows:** Generous vertical padding, rounded input wells (`surfaceElevated`), unmistakable checkmark button that highlights the entire completed row with a soft green tint.
4. **Inline Rest Timer:** Floating capsule or bottom bar with smooth progress fill and `-15s / +15s / Skip` controls.

### C. History / Detail View
- Clean summary strip up top (Total Volume, Duration, PRs) followed by a scrollable breakdown of exercises and a **Swift Chart** showing progression over time.

## 6. Spacing & Corner Radius System
- **8pt Rhythm** (`4pt` only for tight icon-to-text gaps):
  - `4pt` — Inline icon/label gap
  - `8pt` — Tight element pairing (label + value)
  - `12pt` — Compact grid gap / internal row padding
  - `16pt` — Standard `surfaceCard` padding and horizontal screen margins (iOS)
  - `24pt`–`32pt` — Major section separation; generous breathing room
- **Concentric Radii:** Outer cards `18–20 pt` → inner wells/buttons `10–12 pt` → pills/badges `Capsule()`.
- **Readable Width:** Constrain wide-screen text and single-column forms on iPad/Mac to roughly `640–720 pt` max width so lines don't stretch awkwardly.

## 7. Motion, Haptics & Feedback
- Use `.snappy` for toggles, set checkmarks, and timer controls; `.smooth` for card expansions and chart transitions.
- Use `.contentTransition(.numericText())` on changing timers, counters, and metric totals.
- Use `.sensoryFeedback(...)` on iOS for set completion, rest-timer completion, and PR milestones.
- Always respect `@Environment(\.accessibilityReduceMotion)`.

## 8. Required UI States
Every primary screen must cleanly implement:
1. **Populated:** Realistic sample data inside `#Preview` blocks.
2. **Loading:** Subtle `.redacted(reason: .placeholder)` or native `ProgressView`.
3. **Empty:** Native `ContentUnavailableView` with a clear SF Symbol, short explanation, and primary CTA button.
4. **Error:** Non-blocking banner or alert with a retry button.

## 9. Accessibility & Quality Gate
- Every icon-only button has an `.accessibilityLabel`.
- Composite metric cards combine children cleanly for VoiceOver (`.accessibilityElement(children: .combine)`).
- Test Light Mode, Dark Mode, and a larger Dynamic Type size (`accessibilityLarge`) in `#Preview` blocks.
