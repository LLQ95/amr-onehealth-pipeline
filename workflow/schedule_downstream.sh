#!/bin/bash
# Wait for the running full-scale workflow to finish, then launch the
# downstream verification and analysis. The script is intended to run under
# setsid so it survives the SSH session that starts it.
set -euo pipefail

TARGET_PID="${1:?full-scale workflow pid required}"
PROJECT_ROOT=/shared/data-3_48T/lilanqi/amr-onehealth
LOG="$PROJECT_ROOT/logs/downstream_wait.log"
mkdir -p "$PROJECT_ROOT/logs"

stamp() {
    date '+%Y-%m-%d %H:%M:%S'
}

echo "[$(stamp)] waiting for full-scale workflow pid $TARGET_PID" >> "$LOG"
while kill -0 "$TARGET_PID" 2>/dev/null; do
    sleep 30
done
echo "[$(stamp)] workflow pid $TARGET_PID exited" >> "$LOG"

# Give the shell a moment to release any last child processes.
sleep 10

results="$PROJECT_ROOT/results/full_scale"
if [ ! -s "$results/mash_dist.tsv" ]; then
    echo "[$(stamp)] ERROR mash matrix missing, aborting downstream" >> "$LOG"
    exit 1
fi
if [ ! -s "$results/extended_table.tsv" ]; then
    echo "[$(stamp)] ERROR extended table missing, aborting downstream" >> "$LOG"
    exit 1
fi

echo "[$(stamp)] starting run_full_downstream.sh" >> "$LOG"
bash "$PROJECT_ROOT/workflow/run_full_downstream.sh" >> "$LOG" 2>&1
echo "[$(stamp)] downstream run completed" >> "$LOG"
