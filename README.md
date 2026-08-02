# Ludus

A native iOS workout tracker — a personal replacement for the Strong app.

Log workouts set by set, build reusable templates, track personal records and
body measurements, and browse a 1,324-exercise library with animated
demonstrations. A rest timer with a Live Activity and local notification runs
between sets, and history imports straight from a Strong CSV export. iPhone
only, portrait, iOS 26+.

Stock SwiftUI throughout: system controls, system navigation, system colours,
Dynamic Type. There is no custom design system beyond
[`Tokens.swift`](Packages/LudusUI/Sources/LudusUI/Tokens.swift), and that is a
deliberate constraint rather than an oversight.

## Setup

Needs Xcode 26+, [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`), and Python 3 (system Python is fine).

```sh
./Scripts/fetch_media.sh     # clone the dataset, copy ~2,600 GIFs/thumbnails, rebuild the seed JSON
xcodegen generate            # produce Ludus.xcodeproj from project.yml
open Ludus.xcodeproj
```

`Ludus.xcodeproj` and `Assets/exercise-media/` are both gitignored — the project
is generated and the media (~140 MB) is fetched. Re-run `xcodegen generate`
after adding, removing or moving any source file.

Command line:

```sh
xcodebuild -project Ludus.xcodeproj -scheme Ludus \
  -destination 'platform=iOS Simulator,name=iPhone 17' build

cd Packages/LudusCore && swift test    # 334 tests, no simulator needed
```

## Architecture

```
project.yml                  XcodeGen spec — the source of truth for the project
Ludus/                       app target
  LudusApp.swift             @main; builds the ModelContainer and seeds on first launch
  RootTabView.swift          the five tabs
  Features/<Tab>/            one directory per tab, one view each
  Resources/seed/            exercises_seed.json (committed, ~1 MB)
  Resources/Assets.xcassets  placeholder AppIcon + AccentColor
Packages/LudusCore/          SwiftData models + pure logic (no UI)
Packages/LudusUI/            design tokens + shared views (depends on LudusCore)
Scripts/build_seed.py        dataset -> seed JSON + media copy
Scripts/fetch_media.sh       clone/pull the dataset, then run build_seed.py
Assets/exercise-media/       GIFs and thumbnails; gitignored, bundled as a folder reference
```

### LudusCore

Everything the app knows, with no dependency on SwiftUI.

- **Models** — `Exercise`, `WorkoutTemplate` / `TemplateExercise` / `TemplateSet`,
  `Workout` / `WorkoutExercise` / `WorkoutSet`, `BodyMeasurement`.
  `LudusSchema` builds the `ModelContainer`.
- **Logic** — `MassUnit` and `WeightFormatting`, `OneRepMax`, `PRDetector`,
  `PlateCalculator`, `RestTimerState`. All pure values, all unit-tested.
- **Seed** — `SeedExercise`, `ExerciseSeeder`, `ExerciseMedia`.
- **Settings** — `AppSettings`, an `@Observable` wrapper over `UserDefaults`.

### LudusUI

`Tokens`, `GIFView` (ImageIO-backed, no third-party dependencies),
`SetTypeBadge`, `WeightText`, `EmptyStateView`, `ExerciseThumbnail`.

## Conventions

**Weights are stored in kilograms.** Always. `Double`, always kg, everywhere in
the model layer. Pounds exist only at the display boundary — go through
`WeightFormatting` or `AppSettings.formatted(kilograms:)` to render and
`AppSettings.kilograms(fromInput:)` to parse. 1 lb = 0.45359237 kg exactly.

**Reference exercises by `Exercise.id`,** the dataset slug (`barbell-bench-press`)
or a UUID string for custom ones. Workouts and templates store that string in
`exerciseID` *and* keep a convenience relationship; the string is the source of
truth, so history survives an exercise being deleted.

**The schema is CloudKit-ready** even though sync is off. That means: no
`@Attribute(.unique)`, every relationship optional with an explicit inverse,
every non-optional attribute carrying a default, and no ordered relationships —
ordering lives in explicit `order: Int` fields, so read children through
`orderedExercises` / `orderedSets` rather than the raw relationship. Keep new
models to these rules or turning CloudKit on later becomes a migration.

**Swift 6 language mode** is on for both packages and the app target.

## Dataset

Exercises come from
[hasaneyldrm/exercises-dataset](https://github.com/hasaneyldrm/exercises-dataset):
1,324 movements with muscle and equipment metadata, instructions in 10 languages
(Ludus keeps English), plus a 180x180 GIF and a still thumbnail each. Media is
© [Gym visual](https://gymvisual.com/).

`Scripts/build_seed.py` derives a stable slug id from each name, disambiguating
the 8 name collisions by appending the dataset id, and validates that every
record has a name, English instructions and a GIF that exists on disk. Bump
`ExerciseSeeder.currentSeedVersion` when regenerating the JSON — the app re-seeds
on version change, updating library fields in place while leaving user notes,
archived state and custom exercises untouched.
