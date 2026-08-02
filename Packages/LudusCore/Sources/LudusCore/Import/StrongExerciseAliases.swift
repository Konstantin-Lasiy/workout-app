import Foundation

/// Hand-curated Strong name -> seed exercise id.
///
/// `ExerciseNameNormalizer` gets the mechanical cases — `Bench Press (Barbell)`
/// -> `barbell-bench-press` — but Strong and the exercises dataset disagree
/// often enough that automatic matching alone leaves about half a real export
/// unresolved. Every entry below was checked by hand against the seed library.
///
/// Keys are `ExerciseNameNormalizer.aliasKey(for:)` output, so they are immune
/// to casing, punctuation and the stray trailing spaces Strong sometimes writes.
///
/// Where the dataset has no exact equivalent the nearest *movement pattern* is
/// used and noted; where it has nothing close, no entry is added and the name is
/// reported as unmatched so the user decides. `Leg Blasters` is the reference
/// export's only genuinely unmatchable name.
///
/// `StrongExerciseAliasTests` asserts every target id below exists in
/// `exercises_seed.json`, so a dataset regeneration cannot rot this table
/// silently.
public enum StrongExerciseAliases {
    public static let table: [String: String] = [

        // MARK: Curated for the reference export
        //
        // These 25 cover every name in a real 1,695-row export that automatic
        // normalisation missed. Comments record the judgement call where the
        // dataset name is not a literal equivalent.

        "ab-wheel": "wheel-rollerout",
        // Strong's plain "Back Extension" is the bodyweight hyper bench.
        "back-extension": "hyperextension",
        "bicep-curl-barbell": "barbell-curl",
        "bicep-curl-dumbbell": "dumbbell-biceps-curl",
        // Dataset has no rear-foot-elevated entry; the single-leg split squat
        // is the same pattern.
        "bulgarian-split-squat": "dumbbell-single-leg-split-squat",
        "cable-crunch": "cable-kneeling-crunch",
        "cable-fly-low-to-high": "cable-low-fly",
        "cable-row-single-arm": "cable-seated-one-arm-alternate-row",
        "calf-press-on-leg-press": "sled-calf-press-on-leg-press",
        // Strong's unqualified "Chest Fly" is the pec deck.
        "chest-fly": "lever-seated-fly",
        "crunch": "crunch-floor",
        "cycling-indoor": "stationary-bike-run-v-3",
        // The dataset's name for a rope face pull.
        "face-pull-cable": "cable-rear-delt-row-with-rope",
        "lat-pulldown-cable": "cable-pulldown",
        "leg-press": "sled-45-leg-press",
        // No plain standing barbell press in the dataset; the wide-grip
        // military press is the closest standing barbell overhead movement.
        "overhead-press-barbell": "barbell-standing-wide-military-press",
        "overhead-press-cable": "cable-shoulder-press",
        "overhead-press-dumbbell": "dumbbell-standing-overhead-press",
        // Dataset only carries the band version of the anti-rotation press.
        "pallof-press": "band-horizontal-pallof-press",
        // No plain front plank in the dataset.
        "plank": "front-plank-with-twist",
        "reverse-curl-dumbbell": "dumbbell-biceps-curl-reverse",
        "seated-overhead-press-dumbbell": "dumbbell-seated-shoulder-press",
        "squat-barbell": "barbell-full-squat",
        "triceps-extension-cable": "cable-overhead-triceps-extension-rope-attachment",
        "triceps-pushdown-cable-straight-bar": "cable-pushdown",

        // MARK: Common Strong names beyond the reference export
        //
        // Strong's stock library that other users — or this user, later — are
        // likely to have logged. Same rule: every id verified against the seed.

        "front-squat-barbell": "barbell-front-squat",
        "hack-squat-barbell": "barbell-hack-squat",
        "goblet-squat-kettlebell": "kettlebell-goblet-squat",
        "squat-smith-machine": "smith-squat",
        "deadlift-dumbbell": "dumbbell-romanian-deadlift",
        "sumo-deadlift-barbell": "barbell-sumo-deadlift",
        "romanian-deadlift-dumbbell": "dumbbell-romanian-deadlift",
        "hip-thrust-barbell": "barbell-glute-bridge",
        "good-morning-barbell": "barbell-good-morning",
        "lunge-barbell": "barbell-lunge",
        "leg-extension": "lever-leg-extension",
        "lying-leg-curl-machine": "lever-lying-leg-curl",
        "seated-calf-raise-machine": "lever-seated-calf-raise",
        "standing-calf-raise-machine": "lever-standing-calf-raise",
        "standing-calf-raise-barbell": "barbell-standing-calf-raise",

        "incline-bench-press-smith-machine": "smith-incline-bench-press",
        "bench-press-smith-machine": "smith-bench-press",
        "decline-bench-press-barbell": "barbell-decline-bench-press",
        "decline-bench-press-dumbbell": "dumbbell-decline-bench-press",
        "chest-press-cable": "cable-bench-press",
        "chest-fly-dumbbell": "dumbbell-fly",
        "chest-fly-cable": "cable-standing-fly",
        "cable-crossover": "cable-cross-over-revers-fly",
        "pullover-dumbbell": "dumbbell-pullover",

        "lat-pulldown-machine": "lever-front-pulldown",
        "seated-row-machine": "lever-seated-row",
        "bent-over-row-dumbbell": "dumbbell-bent-over-row",
        "t-bar-row": "lever-t-bar-row",
        "shrug-barbell": "barbell-shrug",
        "shrug-dumbbell": "dumbbell-shrug",
        "straight-arm-pulldown-cable": "cable-straight-arm-pulldown",

        "shoulder-press-barbell": "barbell-seated-overhead-press",
        "shoulder-press-dumbbell": "dumbbell-seated-shoulder-press",
        "arnold-press-dumbbell": "dumbbell-arnold-press",
        "lateral-raise-cable": "cable-lateral-raise",
        "lateral-raise-machine": "lever-lateral-raise",
        "front-raise-dumbbell": "dumbbell-front-raise",
        "front-raise-barbell": "barbell-front-raise",
        "rear-delt-fly-dumbbell": "dumbbell-rear-delt-raise",
        "reverse-fly-dumbbell": "dumbbell-rear-delt-raise",
        "upright-row-barbell": "barbell-upright-row",

        "preacher-curl-barbell": "barbell-preacher-curl",
        "preacher-curl-dumbbell": "dumbbell-preacher-curl",
        "concentration-curl-dumbbell": "dumbbell-concentration-curl",
        "bicep-curl-cable": "cable-curl",
        "hammer-curl-cable": "cable-hammer-curl-with-rope",
        "ez-bar-curl": "ez-barbell-curl",
        "skullcrusher-barbell": "barbell-lying-triceps-extension",
        "skullcrusher-dumbbell": "dumbbell-lying-triceps-extension",
        "triceps-extension-dumbbell": "dumbbell-seated-triceps-extension",
        "triceps-pushdown-cable": "cable-pushdown",
        "triceps-rope-pushdown-cable": "cable-pushdown-with-rope-attachment",
        "close-grip-bench-press-barbell": "barbell-close-grip-bench-press",
        "wrist-curl-barbell": "barbell-wrist-curl",

        "sit-up": "sit-up-v-2",
        "side-bend-dumbbell": "dumbbell-side-bend",
        "hanging-knee-raise": "hanging-leg-hip-raise",
        "bicycle-crunch": "air-bike",
        "running-treadmill": "run",
        "walking-treadmill": "walking-on-incline-treadmill",
        "elliptical-machine": "walk-elliptical-cross-trainer",
    ]

    /// Looks up `name`, tolerating casing, punctuation and trailing whitespace.
    public static func id(forStrongName name: String) -> String? {
        table[ExerciseNameNormalizer.aliasKey(for: name)]
    }
}
