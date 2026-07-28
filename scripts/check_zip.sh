#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "Usage: $0 <ZIP_FILE>" >&2
  exit 1
fi

ZIP_FILE="$1"
if [ ! -f "$ZIP_FILE" ]; then
  echo "ZIP not found: $ZIP_FILE" >&2
  exit 2
fi

LOG_FILE="${ZIP_FILE}.test.log"
BAD_FILE="${ZIP_FILE}.bad_crc_files.txt"

set +e
unzip -t "$ZIP_FILE" > "$LOG_FILE" 2>&1
code=$?
set -e

awk '/bad CRC/ {print $2}' "$LOG_FILE" > "$BAD_FILE" || true

echo "zip=$ZIP_FILE"
echo "bytes=$(stat -c %s "$ZIP_FILE")"
echo "sha256=$(sha256sum "$ZIP_FILE" | cut -d' ' -f1)"
echo "unzip_exit=$code"
echo "bad_crc_count=$(grep -c 'bad CRC' "$LOG_FILE" || true)"
echo "mismatch_count=$(grep -c 'mismatching.*local.*filename' "$LOG_FILE" || true)"
echo "log=$LOG_FILE"
echo "bad_crc_list=$BAD_FILE"

grep -Ei 'bad CRC|mismatching|error|At least|No errors' "$LOG_FILE" | tail -n 20 || true

exit "$code"
