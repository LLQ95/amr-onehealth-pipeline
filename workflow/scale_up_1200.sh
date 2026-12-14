#!/bin/bash
# 1,200-isolate balanced workflow (300 per sector). It mirrors scale_up.sh but
# writes to dedicated scale1200 paths so the existing 400-isolate evidence is
# preserved. Regenerable work stays on the local disk; only final evidence is
# published to the shared project path.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

# shellcheck disable=SC1091
source "$PROJECT_ROOT/config/pipeline.conf"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/bin/common/utils.sh"

export EXT_METADATA_DIR="$PROJECT_ROOT/data/processed/scale1200_metadata"
export EXT_RAW_DIR="$PROJECT_ROOT/data/raw/scale1200"
export EXT_FEATURE_DIR="$PROJECT_ROOT/data/processed/scale1200"
export EXT_RESULTS_DIR="$PROJECT_ROOT/results/scale1200"

LOCAL_WORK_ROOT="${LOCAL_WORK_ROOT:-/data/lilanqi/amr-work}"
export WORK_BASE="$LOCAL_WORK_ROOT/scale1200"
export EXT_INTERIM_DIR="$WORK_BASE/interim"
export RAW_BASE="$EXT_RAW_DIR"
export FEAT_BASE="$EXT_FEATURE_DIR"

SCALE_PER_SECTOR=300
SCALE_QUERY_LIMIT=12000

cleanup() {
    rm -rf "$WORK_BASE"
    log "cleaned local work directory"
}
trap cleanup EXIT

mkdir -p "$EXT_METADATA_DIR" "$EXT_RAW_DIR" "$EXT_FEATURE_DIR" \
    "$EXT_RESULTS_DIR" "$WORK_BASE"

log "scale1200 stage 1/7: query candidate summaries"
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

log "scale1200 stage 2/7: parse metadata"
all_metadata="$EXT_METADATA_DIR/all_metadata.tsv"
retry 6 5 python "$PROJECT_ROOT/bin/download/parse_metadata.py" \
    --input "$candidate_json" --output "$all_metadata"

log "scale1200 stage 3/7: select balanced isolates"
selected="$WORK_BASE/selected_accessions.txt"
python "$PROJECT_ROOT/bin/download/select_isolates.py" \
    --metadata "$all_metadata" --output "$selected" \
    --per-sector "$SCALE_PER_SECTOR" --seed "$RANDOM_SEED" \
    --sectors "$EXTENDED_SECTORS"

log "scale1200 stage 4/7: download selected assemblies"
bash "$PROJECT_ROOT/bin/download/fetch_selected.sh" "$selected"

log "scale1200 stage 5/7: dynamic-pool per-isolate analysis"
bash "$PROJECT_ROOT/bin/common/parallel_pool.sh" \
    "$selected" "$PROJECT_ROOT/bin/qc/worker_per_isolate.sh"

log "scale1200 stage 6/7: pairwise mash distance"
bash "$PROJECT_ROOT/bin/analysis/mash_dist.sh"

log "scale1200 stage 7/7: build extended table"
extended_table="$EXT_RESULTS_DIR/extended_table.tsv"
retry 6 5 python "$PROJECT_ROOT/bin/analysis/build_extended_table.py" \
    --metadata "$all_metadata" --feature-dir "$EXT_FEATURE_DIR" \
    --accessions "$selected" --output "$extended_table"

log "scale1200 pipeline finished"
echo "===== sector counts ====="
tail -n +2 "$extended_table" | cut -f2 | sort | uniq -c
