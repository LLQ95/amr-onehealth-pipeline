#!/bin/bash
# Schedule per-isolate workers with a time-aware parallelism limit.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

ACC_FILE=$1
JOBS=$(n_jobs)
log "parallel per-isolate analysis using $JOBS workers (hour $(date +%H))"
mkdir -p "$EXT_INTERIM_DIR/per_isolate"

export PROJECT_ROOT
xargs -a "$ACC_FILE" -P "$JOBS" -I{} bash -c \
    'bash "$PROJECT_ROOT/bin/qc/worker_per_isolate.sh" "{}"'

log "all per-isolate workers completed"
