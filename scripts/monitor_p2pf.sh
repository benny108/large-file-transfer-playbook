#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 3 ]; then
  echo "Usage: $0 <PID_FILE> <LOG_FILE> <OUTPUT_FILE> [INTERVAL_SECONDS]" >&2
  exit 1
fi

PID_FILE="$1"
LOG_FILE="$2"
OUTPUT_FILE="$3"
INTERVAL="${4:-10}"

while true; do
  pid=$(cat "$PID_FILE" 2>/dev/null || true)
  if [ -n "$pid" ] && ps -p "$pid" >/dev/null 2>&1; then
    bytes=$(stat -c %s "$OUTPUT_FILE" 2>/dev/null || echo 0)
    line=$(tr '\r' '\n' < "$LOG_FILE" | grep -E 'download|upload|saved|complete|error|failed' | tail -n 1 || true)
    echo "$(date +%H:%M:%S) bytes=$bytes $line"
    sleep "$INTERVAL"
  else
    echo "$(date +%H:%M:%S) transfer process exited"
    break
  fi
done

stat -c 'final_bytes=%s' "$OUTPUT_FILE" 2>/dev/null || true
tr '\r' '\n' < "$LOG_FILE" | tail -n 30 || true
