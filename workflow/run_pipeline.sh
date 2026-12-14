#!/bin/bash
# Reproducible AMR One Health pipeline entry point.
set -euo pipefail

# Resolve the project root from this script's location so the pipeline runs
# unchanged from any checkout or account without editing hard-coded paths.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

# shellcheck disable=SC1091
source "$PROJECT_ROOT/config/pipeline.conf"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/bin/common/utils.sh"
export RANDOM_SEED

# Always remove the interim working directory when the run ends.
cleanup() {
    if [ -d "$INTERIM_DIR" ]; then
        rm -rf "$INTERIM_DIR"
        log "cleaned interim directory $INTERIM_DIR"
    fi
}
trap cleanup EXIT

mkdir -p "$RAW_DIR" "$INTERIM_DIR" "$PROCESSED_DIR" "$RESULTS_DIR" \
    "$LOG_DIR" "$PROJECT_ROOT/env"

# Record the exact tool versions used in this run.
# shellcheck disable=SC1091
source "$CONDA_BASE/etc/profile.d/conda.sh"
{
    echo "bash $(bash --version | head -1)"
    echo "python $(python --version 2>&1)"
    conda run -n "$ENV_DATASETS" datasets --version | head -1 | sed 's/^/datasets /'
    conda run -n "$ENV_MLST" mlst --version 2>&1 | head -1 | sed 's/^/mlst /'
    conda run -n "$ENV_ABRICATE" abricate --version 2>&1 | head -1 | sed 's/^/abricate /'
} > "$PROJECT_ROOT/env/tool_versions.txt"

log "stage 1/4: fetch public assemblies"
bash "$PROJECT_ROOT/bin/download/fetch_assemblies.sh"

log "stage 2/4: MLST typing"
bash "$PROJECT_ROOT/bin/qc/run_mlst.sh"

log "stage 3/4: AMR gene detection"
bash "$PROJECT_ROOT/bin/amr/detect_amr.sh"

log "stage 4/4: build table and manifest"
python "$PROJECT_ROOT/bin/reporting/build_table.py"
python "$PROJECT_ROOT/bin/reporting/make_manifest.py"

log "pipeline finished"
echo "===== analysis table ====="
column -t -s $'\t' "$RESULTS_DIR/analysis_table.tsv"
echo "===== reproducibility hash ====="
cat "$RESULTS_DIR/repro_hash.txt"
