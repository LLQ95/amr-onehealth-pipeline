#!/bin/bash
# Full-scale workflow over all 16,200 complete E. coli assemblies. It reuses the
# resumable batch download and time-aware worker pool, writes to dedicated
# full-scale paths, and keeps regenerable work on the local disk. The summary
# and metadata are produced by the full_summary step and reused here.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

# shellcheck disable=SC1091
source "$PROJECT_ROOT/config/pipeline.conf"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/bin/common/utils.sh"

META_DIR="$PROJECT_ROOT/data/processed/full_scale_metadata"
export EXT_METADATA_DIR="$META_DIR"
export EXT_RAW_DIR="$PROJECT_ROOT/data/raw/full_scale"
export EXT_FEATURE_DIR="$PROJECT_ROOT/data/processed/full_scale"
export EXT_RESULTS_DIR="$PROJECT_ROOT/results/full_scale"

LOCAL_WORK_ROOT="${LOCAL_WORK_ROOT:-/data/lilanqi/amr-work}"
export WORK_BASE="$LOCAL_WORK_ROOT/full_scale"
export EXT_INTERIM_DIR="$WORK_BASE"
export RAW_BASE="$EXT_RAW_DIR"
export FEAT_BASE="$EXT_FEATURE_DIR"

mkdir -p "$META_DIR" "$EXT_RAW_DIR" "$EXT_FEATURE_DIR" \
  "$EXT_RESULTS_DIR" "$WORK_BASE"

all_metadata="$META_DIR/all_metadata.tsv"
[ -s "$all_metadata" ] || { log "run full_summary first"; exit 1; }

selected="$WORK_BASE/all_accessions.txt"
tail -n +2 "$all_metadata" | cut -f1 | sort -u > "$selected"
log "full-scale accession count: $(wc -l < "$selected")"

log "full stage 1/4: batch download"
bash "$PROJECT_ROOT/bin/download/fetch_selected.sh" "$selected"

log "full stage 2/4: time-aware per-isolate analysis"
bash "$PROJECT_ROOT/bin/common/parallel_pool.sh" \
  "$selected" "$PROJECT_ROOT/bin/qc/worker_per_isolate.sh"

log "full stage 3/4: pairwise mash distance"
bash "$PROJECT_ROOT/bin/analysis/mash_dist.sh"

log "full stage 4/4: build full table"
extended_table="$EXT_RESULTS_DIR/extended_table.tsv"
retry 6 5 python "$PROJECT_ROOT/bin/analysis/build_extended_table.py" \
  --metadata "$all_metadata" --feature-dir "$EXT_FEATURE_DIR" \
  --accessions "$selected" --output "$extended_table"

log "full stage 5/5: verification, descriptives and trade association"
bash "$PROJECT_ROOT/workflow/run_full_downstream.sh"

log "full-scale pipeline finished"
