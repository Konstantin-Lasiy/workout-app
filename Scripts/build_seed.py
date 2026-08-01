#!/usr/bin/env python3
"""Build Ludus's bundled exercise library from the exercises-dataset repo.

Reads the dataset's ``data/exercises.json`` and writes
``Ludus/Resources/seed/exercises_seed.json`` — a trimmed, English-only record
per exercise — then copies the matching GIFs and thumbnails into
``Assets/exercise-media/`` (gitignored; the JSON is committed).

Source: https://github.com/hasaneyldrm/exercises-dataset
Media is (c) Gym visual — https://gymvisual.com/

Usage:
    python3 Scripts/build_seed.py --dataset /path/to/exercises-dataset
    python3 Scripts/build_seed.py --dataset ... --skip-media

Standard library only, by design: this runs on any Mac without a venv.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_SEED_OUTPUT = REPO_ROOT / "Ludus" / "Resources" / "seed" / "exercises_seed.json"
DEFAULT_MEDIA_OUTPUT = REPO_ROOT / "Assets" / "exercise-media"

# Words that stay lowercase inside a name, and tokens that have a fixed casing.
# "up" is deliberately absent: it is nearly always part of a compound movement
# name ("Sit-Up", "Push-Up", "Warm-Up") rather than a preposition.
MINOR_WORDS = {"a", "an", "and", "as", "at", "by", "for", "in", "of", "on", "or", "the", "to", "with"}
FIXED_CASE = {
    "ez": "EZ",
    "v": "V",
    "t": "T",
    "iso": "Iso",
    "bosu": "BOSU",
    "trx": "TRX",
    "smith": "Smith",
    "iii": "III",
    "ii": "II",
}


def slugify(name: str) -> str:
    """Lowercase-hyphenated stable key derived from the exercise name."""
    text = name.lower().replace("&", " and ")
    text = re.sub(r"[^a-z0-9]+", "-", text)
    return text.strip("-")


def title_case(name: str) -> str:
    """Display casing for a dataset name, which arrives all-lowercase.

    Splits on spaces but preserves internal punctuation such as ``3/4`` and
    ``sit-up``, and keeps minor words lowercase unless they lead the name.
    """

    def cap_token(token: str, is_first: bool) -> str:
        if not token:
            return token
        lowered = token.lower()
        if lowered in FIXED_CASE:
            return FIXED_CASE[lowered]
        if not is_first and lowered in MINOR_WORDS:
            return lowered
        # Leading digits/punctuation: capitalise the first letter that exists.
        for index, char in enumerate(token):
            if char.isalpha():
                return token[:index] + char.upper() + token[index + 1 :].lower()
        return token

    words = name.split()
    out = []
    for word_index, word in enumerate(words):
        # Capitalise each hyphen- and slash-separated part, e.g. "sit-up".
        parts = re.split(r"([-/])", word)
        rebuilt = "".join(
            part
            if part in "-/"
            else cap_token(part, is_first=(word_index == 0 and part_index == 0))
            for part_index, part in enumerate(parts)
        )
        out.append(rebuilt)
    return " ".join(out)


def english_instructions(record: dict) -> list[str]:
    """English steps, preferring the pre-split list over the prose blob."""
    steps = (record.get("instruction_steps") or {}).get("en") or []
    steps = [s.strip() for s in steps if isinstance(s, str) and s.strip()]
    if steps:
        return steps
    prose = (record.get("instructions") or {}).get("en") or ""
    return [s.strip() for s in re.split(r"(?<=[.!?])\s+", prose) if s.strip()]


def build(dataset_dir: Path, seed_output: Path, media_output: Path, skip_media: bool) -> int:
    source = dataset_dir / "data" / "exercises.json"
    if not source.exists():
        print(f"error: dataset not found at {source}", file=sys.stderr)
        print("       clone it first: Scripts/fetch_media.sh", file=sys.stderr)
        return 1

    records = json.loads(source.read_text(encoding="utf-8"))
    print(f"Read {len(records)} records from {source}")

    seeds: list[dict] = []
    used_ids: dict[str, int] = {}
    dropped: dict[str, list[str]] = {
        "empty name": [],
        "no english instructions": [],
        "missing gif": [],
    }
    collisions: list[str] = []
    missing_thumbs = 0

    for record in records:
        dataset_id = str(record.get("id", "?"))
        name = (record.get("name") or "").strip()
        if not name:
            dropped["empty name"].append(dataset_id)
            continue

        instructions = english_instructions(record)
        if not instructions:
            dropped["no english instructions"].append(dataset_id)
            continue

        gif_rel = record.get("gif_url") or ""
        gif_name = Path(gif_rel).name if gif_rel else ""
        if not gif_name or not (dataset_dir / gif_rel).exists():
            dropped["missing gif"].append(dataset_id)
            continue

        image_rel = record.get("image") or ""
        thumb_name = Path(image_rel).name if image_rel else ""
        if thumb_name and not (dataset_dir / image_rel).exists():
            thumb_name = ""
            missing_thumbs += 1

        # Stable slug; collisions get the dataset id appended so the key stays
        # deterministic no matter what order the records arrive in.
        base = slugify(name) or f"exercise-{dataset_id}"
        seed_id = base
        if base in used_ids:
            seed_id = f"{base}-{dataset_id}"
            collisions.append(f"{base} -> {seed_id}")
        used_ids[seed_id] = used_ids.get(seed_id, 0) + 1

        seeds.append(
            {
                "id": seed_id,
                "name": title_case(name),
                "category": (record.get("category") or "").strip(),
                "body_part": (record.get("body_part") or "").strip(),
                "target": (record.get("target") or "").strip(),
                "secondary_muscles": [
                    m.strip() for m in (record.get("secondary_muscles") or []) if m and m.strip()
                ],
                "equipment": (record.get("equipment") or "").strip(),
                "instructions": instructions,
                "gif_file_name": gif_name,
                "thumb_file_name": thumb_name or None,
            }
        )

    # Validation gates — a bad seed file is worse than a failed build.
    ids = [s["id"] for s in seeds]
    duplicates = {i for i in ids if ids.count(i) > 1}
    if duplicates:
        print(f"error: duplicate ids after disambiguation: {sorted(duplicates)[:10]}", file=sys.stderr)
        return 1
    if not seeds:
        print("error: no exercises survived validation", file=sys.stderr)
        return 1

    seed_output.parent.mkdir(parents=True, exist_ok=True)
    seed_output.write_text(
        json.dumps(seeds, ensure_ascii=False, indent=1, sort_keys=True) + "\n",
        encoding="utf-8",
    )

    copied = 0
    if not skip_media:
        media_output.mkdir(parents=True, exist_ok=True)
        for seed in seeds:
            for name, folder in ((seed["gif_file_name"], "videos"), (seed["thumb_file_name"], "images")):
                if not name:
                    continue
                src = dataset_dir / folder / name
                dst = media_output / name
                if src.exists() and not (dst.exists() and dst.stat().st_size == src.stat().st_size):
                    shutil.copy2(src, dst)
                    copied += 1

    total_dropped = sum(len(v) for v in dropped.values())
    size_kb = seed_output.stat().st_size / 1024
    print()
    print("=== Ludus seed build ===")
    print(f"  input records   : {len(records)}")
    print(f"  written         : {len(seeds)}")
    print(f"  dropped         : {total_dropped}")
    for reason, items in dropped.items():
        if items:
            print(f"      {reason:<26}: {len(items)} (e.g. {items[:5]})")
    print(f"  slug collisions : {len(collisions)}")
    for line in collisions[:10]:
        print(f"      {line}")
    print(f"  missing thumbs  : {missing_thumbs}")
    print(f"  with gif        : {sum(1 for s in seeds if s['gif_file_name'])}")
    print(f"  with thumbnail  : {sum(1 for s in seeds if s['thumb_file_name'])}")
    print(f"  seed json       : {seed_output} ({size_kb:.0f} KB)")
    if skip_media:
        print("  media           : skipped (--skip-media)")
    else:
        on_disk = len(list(media_output.iterdir()))
        print(f"  media copied    : {copied} file(s); {on_disk} now in {media_output}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dataset", type=Path, required=True, help="path to a clone of exercises-dataset")
    parser.add_argument("--output", type=Path, default=DEFAULT_SEED_OUTPUT, help="seed JSON destination")
    parser.add_argument("--media-dir", type=Path, default=DEFAULT_MEDIA_OUTPUT, help="where GIFs/thumbnails are copied")
    parser.add_argument("--skip-media", action="store_true", help="only regenerate the JSON")
    args = parser.parse_args()
    return build(args.dataset.expanduser().resolve(), args.output, args.media_dir, args.skip_media)


if __name__ == "__main__":
    raise SystemExit(main())
