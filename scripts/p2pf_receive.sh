#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 3 ]; then
  echo "Usage: $0 <PAIR_CODE> <DEST_DIR> <P2PF_BIN> [OUTPUT_LOG_PREFIX]" >&2
  exit 1
fi

PAIR_CODE="$1"
DEST_DIR="$2"
P2PF_BIN="$3"
LOG_PREFIX="${4:-p2pf-${PAIR_CODE}}"

mkdir -p "$DEST_DIR"
cd "$DEST_DIR"

nohup "$P2PF_BIN" get "$PAIR_CODE" > "${LOG_PREFIX}.log" 2>&1 < /dev/null &
echo $! > "${LOG_PREFIX}.pid"

sleep 3
pid=$(cat "${LOG_PREFIX}.pid")
echo "PID=$pid"
ps -p "$pid" -o pid=,etime=,stat=,cmd= || true
tr '\r' '\n' < "${LOG_PREFIX}.log" | tail -n 30 || true
