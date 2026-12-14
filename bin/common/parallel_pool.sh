#!/bin/bash
# Fault-tolerant worker pool. The time-aware job cap is re-evaluated before
# every launch, so the pool expands overnight and contracts during the day.
# A worker failure does not abort the run: pending isolates are detected from
# missing outputs and retried across several rounds. The scheduling uses only
# features available in bash 4.2, so it works on the system /bin/bash.
#
# usage: parallel_pool.sh accession_file worker_script
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

acc_file=$1
worker=$2
mapfile -t items < "$acc_file"
total=${#items[@]}

is_complete() {
    local acc=$1
    local fb="${FEAT_BASE:-$EXT_FEATURE_DIR}"
    [ -s "$fb/mlst/$acc.tsv" ] && [ -s "$fb/abricate/$acc.tsv" ] \
        && [ -s "$fb/mob/$acc.tsv" ] && [ -s "$fb/mash/$acc.msh" ]
}

round=1
while [ "$round" -le 3 ]; do
    pending=()
    for acc in "${items[@]}"; do
        if is_complete "$acc"; then
            :
        else
            pending+=("$acc")
        fi
    done

    if [ "${#pending[@]}" -eq 0 ]; then
        log "all $total isolates complete"
        break
    fi

    n=${#pending[@]}
    log "round $round: $n pending isolates of $total"
    idx=0
    while [ "$idx" -lt "$n" ]; do
        cap=$(n_jobs)
        running=$(jobs -rp | wc -l)
        if [ "$running" -lt "$cap" ]; then
            acc=${pending[$idx]}
            bash "$worker" "$acc" &
            idx=$((idx + 1))
        else
            sleep 3
        fi
    done
    wait
    round=$((round + 1))
done

incomplete=0
for acc in "${items[@]}"; do
    if is_complete "$acc"; then
        :
    else
        log "still incomplete: $acc"
        incomplete=$((incomplete + 1))
    fi
done

if [ "$incomplete" -gt 0 ]; then
    log "$incomplete of $total isolates could not be completed"
    exit 1
fi
log "pool verified all $total isolates"
