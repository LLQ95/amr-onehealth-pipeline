#!/bin/bash
# Build a pairwise mash distance matrix from the per-isolate sketches.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

mkdir -p "$EXT_RESULTS_DIR"
mapfile -t sketches < <(find "$EXT_FEATURE_DIR/mash" -name '*.msh' | sort)
log "combining ${#sketches[@]} sketches"

combined="$EXT_INTERIM_DIR/all_isolates"
mash paste "$combined" "${sketches[@]}"
mash dist -t "$combined.msh" "$combined.msh" \
    > "$EXT_RESULTS_DIR/mash_dist.tsv"
rm -f "$combined.msh"
log "mash distance matrix written to $EXT_RESULTS_DIR/mash_dist.tsv"
