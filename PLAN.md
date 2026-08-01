# Workout App — Plan

A native iOS workout tracker replicating what Strong does well: fast in-gym set logging, rest timers, workout templates, exercise history, charts, and PRs.

## 1. Open-source resources

### Exercise data + media

| Resource | What it has | License | Verdict |
|---|---|---|---|
| [free-exercise-db](https://github.com/yuhonas/free-exercise-db) (yuhonas) | 800+ exercises as JSON (name, force, level, mechanic, equipment, primary/secondary muscles, instructions, category) + 2 JPG photos per exercise (start/end position) | **Unlicense (public domain)** | ✅ **Primary data source.** Safe to bundle in a shipping app, no strings attached. |
| [ExerciseDB](https://github.com/ExerciseDB/exercisedb-api) | 11,000+ exercises, 5,000+ GIFs, videos — this is "the GIF repo" most people mean | Code is AGPL-3.0, but the **GIF media is proprietary** (freemium API, rate-limited, not redistributable) | ⚠️ Fine for personal prototyping via API; risky to bundle GIFs or depend on for a shipped app. |
| [exercises-dataset](https://github.com/hasaneyldrm/exercises-dataset) (hasaneyldrm) | 1,324 exercises with 180×180 GIFs *in the repo*, instructions in 10 languages, muscle/equipment metadata | MIT for data/code, but GIFs are **© Gymvisual**, redistributed "with permission" — that permission doesn't transfer to you | ⚠️ Great for a personal-use build; don't ship the GIFs to the App Store. |
| [wrkout/exercises.json](https://github.com/wrkout/exercises.json) | 2,500+ exercises, images, videos | Public domain claim, but sourced scrapes — provenance murky | Backup / enrichment source. |
| [exercemus/exercises](https://github.com/exercemus/exercises) | Curated merge of wger + exercises.json | open | Backup / enrichment source. |

**Recommendation:** bundle **free-exercise-db** (public domain, includes images and rich metadata) as the built-in exercise library. For animated demos, either (a) accept static start/end photos like the bundled JPGs, (b) use the exercises-dataset GIFs locally while this is a personal app, or (c) later license Gymvisual GIFs (~cheap one-time packs) if you ever distribute.

### Reference apps to learn from

- [Iron](https://github.com/kabouzeid/Iron) — GPL-3.0 SwiftUI weightlifting tracker, closest open-source analog to Strong. Multi-target project (widgets, Watch app, Siri intents). Read for architecture ideas; don't copy code unless you're OK with GPL.
- [OpenWorkoutTracker](https://github.com/msimms/OpenWorkoutTracker) — MPL-2.0, broader (cardio + strength), Bluetooth sensors.
- [Liftosaur](https://github.com/astashov/liftosaur) — not iOS-native but has excellent progressive-overload/program logic worth studying.
- [wger](https://github.com/wger-project/wger) — open-source fitness server; useful if you ever want a self-hosted sync backend.

## 2. Feature parity with Strong

**In-gym logging (the core loop — this must be fast)**
- Start workout from template or empty; exercises → sets (weight × reps)
- "Previous" column showing last session's numbers per set (key Strong feature)
- Check off set → rest timer auto-starts
- Set types: warm-up, normal, failure, drop set; RPE optional
- Plate calculator; per-exercise notes; supersets
- Add/swap/reorder exercises mid-workout
- Workout survives app kill / phone lock (persist in-progress state)

**Rest timer**
- Per-exercise default durations, +30s/-30s adjust
- Live Activity on lock screen / Dynamic Island + local notification when done

**Templates & programs**
- Create/edit templates, folders, duplicate, start-from-template
- "Last performed" info on template cards

**History & analytics**
- Calendar + list of past workouts, edit past workouts
- Per-exercise history: sets/reps/weight per session
- Charts (Swift Charts): 1RM estimate (Epley/Brzycki), total volume, best set, body weight
- PRs: heaviest weight, best 1RM, best set volume — with in-app PR badges when you beat one
- Measurements tracking (body weight, body parts)

**Exercise library**
- ~870 bundled exercises, searchable, filter by muscle/equipment
- Exercise detail: instructions, images/GIF, history, charts, PRs tabs
- Custom exercises (name, muscle group, equipment, type: barbell/dumbbell/machine/bodyweight/duration/distance)

**Platform integration (later phases)**
- HealthKit: write workouts + body weight, read body weight
- Apple Watch companion for set logging
- Widgets (streak, next workout), Siri shortcuts
- CSV export (Strong-compatible format so you can import your own Strong history!)

## 3. Tech stack

- **SwiftUI + SwiftData** (iOS 17+ target; SwiftData is mature enough and much less boilerplate than Core Data)
- **Swift Charts** for all analytics
- **ActivityKit** for rest-timer Live Activity; UserNotifications for timer-done alerts
- **CloudKit** sync via SwiftData's built-in support (free, private, no server to run — this is why Strong charges a subscription and we don't have to)
- **HealthKit** for workout/body-weight sync
- No backend at all. Local-first, CloudKit for backup/sync. (Supabase not needed unless you later want social features.)

## 4. Data model sketch

```
Exercise        id, name, category, equipment, primaryMuscles[], secondaryMuscles[],
                instructions[], imagePaths[], isCustom, restDefault
WorkoutTemplate id, name, folder, notes, order, [TemplateExercise]
TemplateExercise exercise→, order, [TemplateSet(targetReps, targetWeight?, type)]
Workout         id, startDate, endDate, name, notes, templateRef?, [WorkoutExercise]
WorkoutExercise exercise→, order, supersetGroup?, notes, [WorkoutSet]
WorkoutSet      order, weight, reps, type(warmup/normal/failure/drop), rpe?, isCompleted,
                completedAt
BodyMeasurement date, type(weight/bodyfat/…), value
```

PRs and 1RM are **computed** from history (with a small cached index for speed), not stored — avoids denormalization bugs when editing past workouts.

Exercise IDs from free-exercise-db are stable slugs (`Barbell_Bench_Press`) — use them as natural keys so re-importing/updating the dataset is safe.

## 5. Roadmap

**Phase 1 — Core loop (MVP you can actually train with)**
1. Xcode project, SwiftData models, seed importer for free-exercise-db JSON + images
2. Exercise library screen (search/filter/detail)
3. Active workout screen: add exercises, log sets, previous-column, check-off
4. Rest timer (in-app + notification)
5. Workout history list + detail

**Phase 2 — Templates & polish**
6. Templates CRUD, folders, start-from-template, last-performed
7. Set types, supersets, plate calculator, exercise notes
8. In-progress workout persistence/resume, edit past workouts

**Phase 3 — Analytics**
9. Per-exercise charts (1RM, volume, best set), PR detection + badges
10. Measurements + body-weight chart, workout summary stats (duration, volume, PR count)

**Phase 4 — Platform**
11. Live Activity / Dynamic Island rest timer
12. CloudKit sync, HealthKit, CSV import (Strong export format) / export
13. Watch app, widgets

## 6. Open decisions

- **iOS minimum version**: 17 (SwiftData) vs 18 (nicer SwiftData features). Suggest 17+.
- **GIFs vs photos**: start with bundled public-domain photos; add GIF pack later.
- **Strong data import**: Strong exports CSV — an importer in Phase 4 gets your entire training history into the new app. High value, low effort.
