#!/bin/bash
# Larger-scale overnight workflow. It reuses every downstream module by
# redirecting the extended paths to scale-specific directories.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

# shellcheck disable=SC1091
source "$PROJECT_ROOT/config/pipeline.conf"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/bin/common/utils.sh"

# Redirect all extended paths to scale-specific locations.
export EXT_METADATA_DIR="$PROJECT_ROOT/data/processed/scale_metadata"
export EXT_RAW_DIR="$PROJECT_ROOT/data/raw/scale"
export EXT_INTERIM_DIR="$PROJECT_ROOT/data/interim/scale"
export EXT_FEATURE_DIR="$PROJECT_ROOT/data/processed/scale"
export EXT_RESULTS_DIR="$PROJECT_ROOT/results/scale"
export RAW_BASE="$EXT_RAW_DIR"
export FEAT_BASE="$EXT_FEATURE_DIR"
export WORK_BASE="$EXT_INTERIM_DIR"

SCALE_PER_SECTOR=100
SCALE_QUERY_LIMIT=6000

cleanup() {
    if [ -d "$EXT_INTERIM_DIR" ]; then
        rm -rf "$EXT_INTERIM_DIR"
        log "cleaned scale interim directory"
    fi
}
trap cleanup EXIT

mkdir -p "$EXT_METADATA_DIR" "$EXT_RAW_DIR" "$EXT_INTERIM_DIR" \
    "$EXT_FEATURE_DIR" "$EXT_RESULTS_DIR"

log "scale stage 1/7: query candidate summaries"
activate_env "$ENV_DATASETS"
candidate_json="$EXT_INTERIM_DIR/candidates.json"
datasets summary genome taxon "$TAXON_ID" \
    --assembly-level "$ASSEMBLY_LEVEL" \
    --released-after "$RELEASED_AFTER" \
    --limit "$SCALE_QUERY_LIMIT" > "$candidate_json"
conda deactivate

log "scale stage 2/7: parse metadata"
all_metadata="$EXT_METADATA_DIR/all_metadata.tsv"
python "$PROJECT_ROOT/bin/download/parse_metadata.py" \
    --input "$candidate_json" --output "$all_metadata"

log "scale stage 3/7: select balanced isolates"
selected="$EXT_INTERIM_DIR/selected_accessions.txt"
python "$PROJECT_ROOT/bin/download/select_isolates.py" \
    --metadata "$all_metadata" --output "$selected" \
    --per-sector "$SCALE_PER_SECTOR" --seed "$RANDOM_SEED" \
    --sectors "$EXTENDED_SECTORS"

log "scale stage 4/7: download selected assemblies"
bash "$PROJECT_ROOT/bin/download/fetch_selected.sh" "$selected"

log "scale stage 5/7: dynamic-pool per-isolate analysis"
bash "$PROJECT_ROOT/bin/common/parallel_pool.sh" \
    "$selected" "$PROJECT_ROOT/bin/qc/worker_per_isolate.sh"

log "scale stage 6/7: pairwise mash distance"
bash "$PROJECT_ROOT/bin/analysis/mash_dist.sh"

log "scale stage 7/7: build extended table"
extended_table="$EXT_RESULTS_DIR/extended_table.tsv"
python "$PROJECT_ROOT/bin/analysis/build_extended_table.py" \
    --metadata "$all_metadata" --feature-dir "$EXT_FEATURE_DIR" \
    --accessions "$selected" --output "$extended_table"

log "scale pipeline finished"
echo "===== sector counts ====="
tail -n +2 "$extended_table" | cut -f2 | sort | uniq -c
