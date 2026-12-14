#!/bin/bash
# Run SourceTracker2 Bayesian source attribution for the human sinks.
# The feature table and mapping are built in the local work directory; only
# the final mixing proportions are kept in the results directory.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

out_dir="$EXT_RESULTS_DIR/sourcetracker"
work_base="${WORK_BASE:-$EXT_INTERIM_DIR}"
work_dir="$work_base/sourcetracker"
mkdir -p "$work_dir"
# SourceTracker2 creates the output directory itself and fails if it exists.
rm -rf "$out_dir"
biom="$work_dir/feature_table.biom"
mapping="$work_dir/mapping.tsv"

activate_env "$ENV_SOURCETRACKER"
python "$PROJECT_ROOT/bin/analysis/build_sourcetracker_input.py" \
    --extended-table "$EXT_RESULTS_DIR/extended_table.tsv" \
    --feature-dir "$EXT_FEATURE_DIR" \
    --biom-out "$biom" \
    --mapping-out "$mapping"

JOBS=$(n_jobs)
log "running SourceTracker2 gibbs with $JOBS workers"
sourcetracker2 gibbs \
    --table_fp "$biom" \
    --mapping_fp "$mapping" \
    --output_dir "$out_dir" \
    --jobs "$JOBS" \
    --restarts 5 \
    --burnin 100 \
    --source_rarefaction_depth 0 \
    --sink_rarefaction_depth 0

python "$PROJECT_ROOT/bin/analysis/summarize_attribution.py" \
    --input "$out_dir/mixing_proportions.txt" \
    --output "$out_dir/attribution_summary.tsv"
conda deactivate

log "SourceTracker2 outputs:"
find "$out_dir" -type f | sort
