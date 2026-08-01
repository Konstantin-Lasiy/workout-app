#!/usr/bin/env bash
#
# Populates Assets/exercise-media/ with the exercise GIFs and thumbnails.
#
# Assets/exercise-media is gitignored (~300 MB) and bundled into the app as a
# folder reference, so every fresh clone needs to run this once before building.
#
#   ./Scripts/fetch_media.sh              # clone/pull the dataset, copy media, rebuild the seed JSON
#   ./Scripts/fetch_media.sh --seed-only  # skip the media copy
#
# For now the media comes straight from the upstream GitHub repo. Once the R2
# mirror is up, point MEDIA_BASE_URL at it and swap the clone for a direct
# per-file download; the copy step and everything downstream stay the same.

set -euo pipefail

# Future R2 mirror, e.g. https://media.ludus.app/exercise-media — unused today.
MEDIA_BASE_URL="${MEDIA_BASE_URL:-}"

DATASET_REPO="${DATASET_REPO:-https://github.com/hasaneyldrm/exercises-dataset.git}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATASET_DIR="${DATASET_DIR:-${TMPDIR:-/tmp}/ludus-exercises-dataset}"

SEED_ONLY=0
[[ "${1:-}" == "--seed-only" ]] && SEED_ONLY=1

if [[ -n "$MEDIA_BASE_URL" ]]; then
  echo "note: MEDIA_BASE_URL is set to $MEDIA_BASE_URL but the mirror path is not implemented yet;"
  echo "      falling back to the upstream git clone."
fi

if [[ -d "$DATASET_DIR/.git" ]]; then
  echo "==> Updating dataset in $DATASET_DIR"
  git -C "$DATASET_DIR" pull --ff-only
else
  echo "==> Cloning dataset into $DATASET_DIR (~300 MB, shallow)"
  git clone --depth 1 "$DATASET_REPO" "$DATASET_DIR"
fi

echo "==> Building seed JSON and copying media"
if [[ "$SEED_ONLY" -eq 1 ]]; then
  python3 "$REPO_ROOT/Scripts/build_seed.py" --dataset "$DATASET_DIR" --skip-media
else
  python3 "$REPO_ROOT/Scripts/build_seed.py" --dataset "$DATASET_DIR"
fi

echo "==> Done. Media lives in $REPO_ROOT/Assets/exercise-media"
