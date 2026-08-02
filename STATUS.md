# Ludus — Status & Handoff

> Snapshot: **2026-08-01**. Companion to [PLAN.md](PLAN.md) (original decisions/roadmap) and [README.md](README.md) (architecture/setup). Update this file as work lands; checkboxes below are the live tracker.

## What Ludus is

Personal native iOS workout tracker replacing the Strong app for Konstantin (Costa). Full v1 feature parity was the goal and is **built and running in the simulator**. Not yet on the physical iPhone (blocked on Apple Developer enrollment approval).

- Stack: SwiftUI + SwiftData, iOS 26 target, Swift 6 strict concurrency, XcodeGen (`Ludus.xcodeproj` is generated — run `xcodegen generate` after any file add/move)
- Packages: `LudusCore` (schema + all pure logic, ~358 swift-testing tests), `LudusUI` (tokens, GIFView, shared views); app code in `Ludus/Features/<Tab>/`
- Data: 1,324 exercises + GIFs bundled (hasaneyldrm/exercises-dataset; © Gymvisual — personal use only, do not distribute). Mirrored to user's Cloudflare R2: bucket `ludus-media`, public `https://pub-ef2c1c57cf8340f98cf46b9c3b1cdefb.r2.dev/ludus-media.tar.gz`
- Weights stored kg internally; display lbs by default (toggle in Settings)
- Schema is CloudKit-compliant since day one (no unique constraints, optional relationships, defaults) — CloudKit itself NOT enabled yet

## Key commands

```bash
xcodegen generate                                  # after adding/moving files
swift test --package-path Packages/LudusCore       # unit tests (~358)
./Scripts/fetch_media.sh                           # fresh clone: populate Assets/exercise-media
```

Build to sim: standard `xcodebuild -project Ludus.xcodeproj -scheme Ludus` with a simulator destination.

## Done

- [x] **Stage 0 foundation** — schema, packages, seed pipeline (1,324/1,324 exercises), app shell, R2 media mirror
- [x] **All 8 feature workstreams** (built by parallel agents, merged with zero conflicts):
  active workout (custom keypad, previous column, supersets, resume-after-kill) · rest timer + Lock Screen Live Activity (`LudusWidgets` extension) · exercise library (search/filters/GIF detail/custom exercises/shared picker) · templates (folders, editor, start-from-template) · history (month list, calendar, edit past workouts) · analytics (Swift Charts: e1RM/volume/max, PR timeline, measurements) · Strong CSV importer · settings + plate calculator + CSV export
- [x] **Integration pass** — all seams wired, fullScreenCover presentation bug root-caused and fixed, full simulator walkthrough green
- [x] **HealthKit** — workout export on finish, body-weight two-way sync, real Settings toggle (entitlement works even with free provisioning)
- [x] **Strong CSV importer validated against the real export** (`strong_workouts.csv`, repo root, **gitignored — personal data, repo is public, never commit it**): 108 workouts / 1,695 sets / 48 of 49 exercises auto-matched / idempotent re-import. Only "Leg Blasters" needs manual mapping. NOT yet run for real by the user.
- [x] **First user-feedback round** (user tests hands-on on the "costa sim" simulator, UDID `AB7432BA-556E-4D36-804B-9687789E1C3B`): keyboard-safe picker Done bar · pinned search header · Most Used/Recent/A–Z sort (Most Used default) · token-based search ("bench barbell" → Barbell Bench Press) · sort popover no-scroll · centered Previous column · notes hidden behind ⋯ → Add Note · finish sheet opens full-height with "What should we do with the N unfinished sets?" (Discard/Complete) + Cancel Workout when nothing completed · two-column template cards · template folder-picker bug (root cause: alert presented from a List-row-hosted sheet) fixed via navigation pushes · Edit buttons moved into their sections

## Blocked / waiting

- [ ] **Apple Developer enrollment approval** (user enrolled, ID verification done, waiting on email). Then, in order:
  - [ ] Sign in confirmed in Xcode → create Apple Development cert (Xcode → Settings → Accounts → Manage Certificates) → read Team ID from `security find-identity -v -p codesigning`
  - [ ] `project.yml`: `DEVELOPMENT_TEAM`, automatic signing (app + LudusWidgets targets)
  - [ ] **CloudKit**: iCloud container entitlement (`iCloud.com.lasiy.ludus`), ModelContainer → `.cloudKitDatabase(.private(...))`; verify sync on device with iCloud account; schema was designed for this — expect config work, not surgery
  - [ ] **Install on the physical iPhone 13** (Developer Mode on, cable trust done?) — then user runs the real Strong import from Settings on-device

## Known gaps / verify when convenient

- [ ] Template card context menu + folder collapse after the grid rewrite (code paths unchanged, agent couldn't re-verify — quick manual check)
- [ ] Live Activity rendering on the Lock Screen has never been visually confirmed (code complete, extension builds; verify on device)
- [ ] Import UI end-to-end with the real CSV (parser/engine fully tested; the screen itself only opened, not driven)
- [ ] App icon is a placeholder — design a real one (Ludus/Colosseum/barbell theme)

## Backlog (post-v1 ideas, none committed)

- Warm-up set calculator; per-exercise bar-weight override
- Widgets (streak / next workout); Siri shortcuts
- Template reorder via drag in the grid (currently context-menu move up/down)
- Rename "Show Archived" if it tests as unclear

## Operational notes for future sessions

- **User tests hands-on** in the live simulator panel ("costa sim", UDID above). Do NOT send screenshot files to the user; report in text. Agents must NEVER drive that device — own device by explicit UDID only; on costa sim exactly three commands are allowed at the end of a task: `simctl install`, `simctl terminate`, `simctl launch`. Do not use the iOS-simulator MCP tool in agents (it grabs the booted device = the user's).
- **Token discipline**: orchestrate from the main session; delegate implementation to Opus (complex) / Sonnet (mechanical) agents. No per-agent simulator screenshot requirements — one verification pass at the end. Foreground commands only in agents (backgrounding caused stall/nudge loops). Don't run many simulators concurrently (8 at once overloaded the machine badly).
- Agents in the shared checkout leak uncommitted WIP into any concurrent build+install → prefer worktrees while the user is actively testing.
- Persistent memory exists in the Claude project memory dir (project facts, these etiquette rules).
- Git: conventional commits; push to `origin main` (github.com/Konstantin-Lasiy/workout-app, public).
