#!/bin/bash
# Larger-scale workflow. Final evidence (assemblies, features and results)
# is stored on the shared project path, while every regenerable work file is
# kept on a local disk so soft-NFS timeouts do not interrupt the analysis.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

# shellcheck disable=SC1091
source "$PROJECT_ROOT/config/pipeline.conf"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/bin/common/utils.sh"

# Final evidence directories on the shared project path.
export EXT_METADATA_DIR="$PROJECT_ROOT/data/processed/scale_metadata"
export EXT_RAW_DIR="$PROJECT_ROOT/data/raw/scale"
export EXT_FEATURE_DIR="$PROJECT_ROOT/data/processed/scale"
export EXT_RESULTS_DIR="$PROJECT_ROOT/results/scale"

# Regenerable work on a local disk.
LOCAL_WORK_ROOT="${LOCAL_WORK_ROOT:-/data/lilanqi/amr-work}"
export WORK_BASE="$LOCAL_WORK_ROOT/scale"
export RAW_BASE="$EXT_RAW_DIR"
export FEAT_BASE="$EXT_FEATURE_DIR"

SCALE_PER_SECTOR=100
SCALE_QUERY_LIMIT=6000

cleanup() {
    rm -rf "$WORK_BASE"
    log "cleaned local work directory"
}
trap cleanup EXIT

mkdir -p "$EXT_METADATA_DIR" "$EXT_RAW_DIR" "$EXT_FEATURE_DIR" \
    "$EXT_RESULTS_DIR" "$WORK_BASE"

log "scale stage 1/7: query candidate summaries"
activate_env "$ENV_DATASETS"
candidate_json="$WORK_BASE/candidates.json"
summary_attempt=1
while [ "$summary_attempt" -le 6 ]; do
    if datasets summary genome taxon "$TAXON_ID" \
        --assembly-level "$ASSEMBLY_LEVEL" \
        --released-after "$RELEASED_AFTER" \
        --limit "$SCALE_QUERY_LIMIT" > "$candidate_json" 2>/dev/null \
        && valid_json "$candidate_json"; then
        break
    fi
    log "summary attempt $summary_attempt/6 failed; backing off"
    sleep $((summary_attempt * 5))
    summary_attempt=$((summary_attempt + 1))
done
valid_json "$candidate_json" || { log "candidate summary could not be retrieved"; exit 1; }
conda deactivate

log "scale stage 2/7: parse metadata"
all_metadata="$EXT_METADATA_DIR/all_metadata.tsv"
retry 6 5 python "$PROJECT_ROOT/bin/download/parse_metadata.py" \
    --input "$candidate_json" --output "$all_metadata"

log "scale stage 3/7: select balanced isolates"
selected="$WORK_BASE/selected_accessions.txt"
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
retry 6 5 python "$PROJECT_ROOT/bin/analysis/build_extended_table.py" \
    --metadata "$all_metadata" --feature-dir "$EXT_FEATURE_DIR" \
    --accessions "$selected" --output "$extended_table"

log "scale pipeline finished"
echo "===== sector counts ====="
tail -n +2 "$extended_table" | cut -f2 | sort | uniq -c
