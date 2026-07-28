#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 4 ]; then
  cat >&2 <<'USAGE'
Usage:
  repair_zip_from_patch.sh <TARGET_ZIP> <PATCH_ZIP> <BAD_LIST> <ROOT_PREFIX>

Example:
  repair_zip_from_patch.sh dataset.zip dataset_patch.zip dataset.zip.bad_crc_files.txt dataset

PATCH_ZIP may contain files either with ROOT_PREFIX/ prefix or without it.
USAGE
  exit 1
fi

TARGET_ZIP="$1"
PATCH_ZIP="$2"
BAD_LIST="$3"
ROOT_PREFIX="$4"

WORK_DIR=$(mktemp -d)
cleanup() { rm -rf "$WORK_DIR"; }
trap cleanup EXIT

for f in "$TARGET_ZIP" "$PATCH_ZIP" "$BAD_LIST"; do
  [ -f "$f" ] || { echo "Missing file: $f" >&2; exit 2; }
done

TARGET_ABS=$(readlink -f "$TARGET_ZIP")
PATCH_ABS=$(readlink -f "$PATCH_ZIP")
BAD_ABS=$(readlink -f "$BAD_LIST")

unzip -q "$PATCH_ABS" -d "$WORK_DIR/patch_extract"
find "$WORK_DIR/patch_extract" -type f | sed "s#^$WORK_DIR/patch_extract/##" | sort > "$WORK_DIR/patch_files.txt"

mkdir -p "$WORK_DIR/patch_update_root"
if grep -q "^${ROOT_PREFIX}/" "$WORK_DIR/patch_files.txt"; then
  cp -a "$WORK_DIR/patch_extract/${ROOT_PREFIX}" "$WORK_DIR/patch_update_root/"
else
  mkdir -p "$WORK_DIR/patch_update_root/${ROOT_PREFIX}"
  shopt -s dotglob
  cp -a "$WORK_DIR/patch_extract"/* "$WORK_DIR/patch_update_root/${ROOT_PREFIX}/"
  shopt -u dotglob
fi

find "$WORK_DIR/patch_update_root" -type f | sed "s#^$WORK_DIR/patch_update_root/##" | sort > "$WORK_DIR/patch_files_prefixed.txt"
sort "$BAD_ABS" > "$WORK_DIR/bad_sorted.txt"

comm -23 "$WORK_DIR/bad_sorted.txt" "$WORK_DIR/patch_files_prefixed.txt" > "$WORK_DIR/missing.txt"
comm -13 "$WORK_DIR/bad_sorted.txt" "$WORK_DIR/patch_files_prefixed.txt" > "$WORK_DIR/extra.txt"

echo "bad_count=$(wc -l < "$WORK_DIR/bad_sorted.txt")"
echo "patch_file_count=$(wc -l < "$WORK_DIR/patch_files_prefixed.txt")"
echo "missing_count=$(wc -l < "$WORK_DIR/missing.txt")"
echo "extra_count=$(wc -l < "$WORK_DIR/extra.txt")"

if [ -s "$WORK_DIR/missing.txt" ]; then
  echo "Missing files in patch:" >&2
  cat "$WORK_DIR/missing.txt" >&2
  exit 3
fi

BACKUP="${TARGET_ABS}.before_patch_$(date +%Y%m%d_%H%M%S)"
cp -a --reflink=auto "$TARGET_ABS" "$BACKUP" 2>/dev/null || cp -a "$TARGET_ABS" "$BACKUP"
echo "backup=$BACKUP"

zip -q -d "$TARGET_ABS" -@ < "$BAD_ABS"
(
  cd "$WORK_DIR/patch_update_root"
  zip -q -r "$TARGET_ABS" "$ROOT_PREFIX"
)

echo "patched_bytes=$(stat -c %s "$TARGET_ABS")"
echo "patched_sha256=$(sha256sum "$TARGET_ABS" | cut -d' ' -f1)"
echo "Run validation: unzip -tq '$TARGET_ABS'"
