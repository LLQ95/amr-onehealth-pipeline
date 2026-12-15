#!/bin/bash
# Run the full-scale downstream analyses after the genomic workflow has
# produced the all-pair Mash matrix and the extended isolate table. Every
# path can be overridden through environment variables; the defaults match
# the full-scale layout used by full_scale.sh.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

# shellcheck disable=SC1091
source "$PROJECT_ROOT/config/pipeline.conf"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/bin/common/utils.sh"

FULL_FEATURE_DIR="${FULL_FEATURE_DIR:-$PROJECT_ROOT/data/processed/full_scale}"
FULL_RESULTS_DIR="${FULL_RESULTS_DIR:-$PROJECT_ROOT/results/full_scale}"
FULL_METADATA="${FULL_METADATA:-$PROJECT_ROOT/data/processed/full_scale_metadata/all_metadata.tsv}"
FULL_ACCESSIONS="${FULL_ACCESSIONS:-/data/lilanqi/amr-work/full_scale/all_accessions.txt}"
TRADE_EDGES="${TRADE_EDGES:-$PROJECT_ROOT/results/trade/trade_edges_aggregate.tsv}"

export EXT_FEATURE_DIR="$FULL_FEATURE_DIR"
export EXT_RESULTS_DIR="$FULL_RESULTS_DIR"

log "stage A: verify feature completeness"
bash "$PROJECT_ROOT/bin/qc/verify_full_scale.sh" "$FULL_ACCESSIONS"

log "stage B: build extended isolate table if absent"
if [ ! -s "$FULL_RESULTS_DIR/extended_table.tsv" ]; then
    python "$PROJECT_ROOT/bin/analysis/build_extended_table.py" \
        --metadata "$FULL_METADATA" \
        --feature-dir "$FULL_FEATURE_DIR" \
        --accessions "$FULL_ACCESSIONS" \
        --output "$FULL_RESULTS_DIR/extended_table.tsv"
else
    log "extended table already present, skipping"
fi

log "stage C: stratified descriptive statistics"
python "$PROJECT_ROOT/bin/analysis/full_scale_descriptives.py" \
    --input "$FULL_RESULTS_DIR/extended_table.tsv" \
    --output-dir "$FULL_RESULTS_DIR/descriptives"

log "stage D: trade versus genomic distance association"
python "$PROJECT_ROOT/bin/analysis/trade_amr_link.py" \
    --mash "$FULL_RESULTS_DIR/mash_dist.tsv" \
    --table "$FULL_RESULTS_DIR/extended_table.tsv" \
    --trade-edges "$TRADE_EDGES" \
    --out-dir "$FULL_RESULTS_DIR/trade_link"

log "full-scale downstream analysis finished"
