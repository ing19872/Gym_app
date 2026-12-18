# Project Collaboration & Model Usage Strategy

## Language & Engineering Discipline
- Use **British English** (en-GB) for chat responses, documentation, comments, and user-facing copy.
- Keep `main` green: build on feature branches, follow TDD (`test-driven-development`), and merge via Pull Requests after a whole-branch `requesting-code-review` pass.

## Model Selection & Quota Strategy (Next Step Blocks)
Always end every stage with a **Next Step** footnote containing:
1. **Recommended model & effort level:**
   - **Orchestrator (Neon + Hydrogen):** Default for execution-heavy implementation tasks (e.g. Plan 2 Tasks 4–10: Python ML pipeline, `VBTCamera` capture/calibration/storage, Live HUD, Post-Set Clip Review, Velocity Charts) to conserve weekly Neon quota.
   - **Gemini 4 Neon (Medium / High):** Use for deep algorithmic walkthroughs (e.g. Plan 2 Task 3 `RepSegmenter` state machines), architectural decisions, tricky debugging, and **whole-branch code reviews** (`requesting-code-review`) before merging PRs.
2. **Your choices for the next step:**
   - **Context:** Continue here vs `/compact` vs start a fresh chat (recommended at clean PR boundaries to save quota).
   - **Ownership:** Implement it yourself from failing tests + signatures (best for core logic) vs have the AI implement + explain it (best for boilerplate/plumbing).
3. **Exact prompt + skills to trigger.**
