#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "Usage: $0 <ZIP_FILE> <ENTRY_PATH_WITH_HEADER_WARNING>" >&2
  exit 1
fi

ZIP_FILE="$1"
ENTRY="$2"
WORK_DIR=$(mktemp -d)
cleanup() { rm -rf "$WORK_DIR"; }
trap cleanup EXIT

set +e
unzip -q "$ZIP_FILE" "$ENTRY" -d "$WORK_DIR" > "$WORK_DIR/unzip.log" 2>&1
code=$?
set -e
cat "$WORK_DIR/unzip.log" || true

if [ ! -f "$WORK_DIR/$ENTRY" ]; then
  echo "Failed to extract entry: $ENTRY" >&2
  exit 2
fi

zip -q -d "$ZIP_FILE" "$ENTRY"
(
  cd "$WORK_DIR"
  zip -q "$ZIP_FILE" "$ENTRY"
)

echo "fixed_entry=$ENTRY"
echo "sha256=$(sha256sum "$ZIP_FILE" | cut -d' ' -f1)"
