#!/bin/bash
# Extended multi-sector One Health pipeline entry point.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

# shellcheck disable=SC1091
source "$PROJECT_ROOT/config/pipeline.conf"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/bin/common/utils.sh"
export RANDOM_SEED

cleanup() {
    if [ -d "$EXT_INTERIM_DIR" ]; then
        rm -rf "$EXT_INTERIM_DIR"
        log "cleaned extended interim directory"
    fi
}
trap cleanup EXIT

mkdir -p "$EXT_METADATA_DIR" "$EXT_RAW_DIR" "$EXT_INTERIM_DIR" \
    "$EXT_FEATURE_DIR" "$EXT_RESULTS_DIR"

log "stage 1/7: query candidate summaries"
activate_env "$ENV_DATASETS"
candidate_json="$EXT_INTERIM_DIR/candidates.json"
datasets summary genome taxon "$TAXON_ID" \
    --assembly-level "$ASSEMBLY_LEVEL" \
    --released-after "$RELEASED_AFTER" \
    --limit "$CANDIDATE_QUERY_LIMIT" > "$candidate_json"
conda deactivate

log "stage 2/7: parse metadata and assign sectors"
all_metadata="$EXT_METADATA_DIR/all_metadata.tsv"
python "$PROJECT_ROOT/bin/download/parse_metadata.py" \
    --input "$candidate_json" --output "$all_metadata"

log "stage 3/7: select balanced isolates"
selected="$EXT_INTERIM_DIR/selected_accessions.txt"
python "$PROJECT_ROOT/bin/download/select_isolates.py" \
    --metadata "$all_metadata" --output "$selected" \
    --per-sector "$PER_SECTOR" --seed "$RANDOM_SEED" \
    --sectors "$EXTENDED_SECTORS"

log "stage 4/7: download selected assemblies"
bash "$PROJECT_ROOT/bin/download/fetch_selected.sh" "$selected"

log "stage 5/7: parallel per-isolate analysis"
bash "$PROJECT_ROOT/bin/qc/run_parallel_workers.sh" "$selected"

log "stage 6/7: pairwise mash distance"
bash "$PROJECT_ROOT/bin/analysis/mash_dist.sh"

log "stage 7/7: build extended table"
extended_table="$EXT_RESULTS_DIR/extended_table.tsv"
python "$PROJECT_ROOT/bin/analysis/build_extended_table.py" \
    --metadata "$all_metadata" --feature-dir "$EXT_FEATURE_DIR" \
    --accessions "$selected" --output "$extended_table"

log "extended pipeline finished"
echo "===== extended table (first rows) ====="
head -6 "$extended_table"
echo "===== sector counts ====="
tail -n +2 "$extended_table" | cut -f2 | sort | uniq -c
