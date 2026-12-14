#!/bin/bash
# Resume the extended pipeline after the mob_typer argument fix.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

# shellcheck disable=SC1091
source "$PROJECT_ROOT/config/pipeline.conf"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/bin/common/utils.sh"

cleanup() {
    if [ -d "$EXT_INTERIM_DIR" ]; then
        rm -rf "$EXT_INTERIM_DIR"
        log "cleaned extended interim directory"
    fi
}
trap cleanup EXIT

mkdir -p "$EXT_INTERIM_DIR/resume" "$EXT_RESULTS_DIR"
acc_list="$EXT_INTERIM_DIR/accessions.txt"
ls -1 "$EXT_RAW_DIR"/*.fna | xargs -n1 basename | sed 's/\.fna$//' \
    | sort > "$acc_list"

JOBS=$(n_jobs)
log "resume plasmid typing and mash using $JOBS workers"
xargs -a "$acc_list" -P "$JOBS" -I{} bash -c \
    'bash "$PROJECT_ROOT/bin/qc/resume_worker.sh" "{}"'

log "building pairwise mash distance matrix"
bash "$PROJECT_ROOT/bin/analysis/mash_dist.sh"

log "building extended table"
extended_table="$EXT_RESULTS_DIR/extended_table.tsv"
python "$PROJECT_ROOT/bin/analysis/build_extended_table.py" \
    --metadata "$EXT_METADATA_DIR/all_metadata.tsv" \
    --feature-dir "$EXT_FEATURE_DIR" \
    --accessions "$acc_list" \
    --output "$extended_table"

echo "===== extended table (first rows) ====="
head -6 "$extended_table"
echo "===== sector counts ====="
tail -n +2 "$extended_table" | cut -f2 | sort | uniq -c
