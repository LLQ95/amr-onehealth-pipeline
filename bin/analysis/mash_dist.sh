#!/bin/bash
# Build a pairwise mash distance matrix from the per-isolate sketches.
# The combined sketch is created in the local work directory; only the
# final matrix is written to the results directory, with retries.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

mkdir -p "$EXT_RESULTS_DIR"
work_base="${WORK_BASE:-$EXT_INTERIM_DIR}"
mkdir -p "$work_base"

mapfile -t sketches < <(find "$EXT_FEATURE_DIR/mash" -name '*.msh' | sort)
log "combining ${#sketches[@]} sketches"

combined="$work_base/all_isolates"
mash paste "$combined" "${sketches[@]}"

out="$EXT_RESULTS_DIR/mash_dist.tsv"
mash_attempt=1
while [ "$mash_attempt" -le 6 ]; do
    rm -f "$out"
    if mash dist -p "$(n_jobs)" -t "$combined.msh" "$combined.msh" > "$out" \
        && [ -s "$out" ]; then
        break
    fi
    log "mash dist attempt $mash_attempt/6 failed"
    sleep 5
    mash_attempt=$((mash_attempt + 1))
done

rm -f "$combined.msh"
[ -s "$out" ] || { log "mash distance matrix could not be written"; exit 1; }
log "mash distance matrix written to $out"
