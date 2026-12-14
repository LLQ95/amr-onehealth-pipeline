#!/bin/bash
# Dynamic worker pool that re-evaluates the time-aware job cap before every
# launch. The pool therefore expands to the full core count overnight and
# contracts to the daytime cap without restarting the workflow.
#
# usage: parallel_pool.sh accession_file worker_script
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

acc_file=$1
worker=$2
mapfile -t items < "$acc_file"
total=${#items[@]}
idx=0

log "dynamic pool starting for $total items"
while [ "$idx" -lt "$total" ]; do
    cap=$(n_jobs)
    running=$(jobs -rp | wc -l)
    if [ "$running" -lt "$cap" ]; then
        acc=${items[$idx]}
        bash "$worker" "$acc" &
        idx=$((idx + 1))
        if [ $((idx % 25)) -eq 0 ]; then
            log "launched $idx/$total (cap $cap, running $running)"
        fi
    else
        wait -n
    fi
done
wait
log "dynamic pool finished all $total items"
