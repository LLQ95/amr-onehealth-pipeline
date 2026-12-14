#!/bin/bash
# Source attribution entry point for the 400-isolate scale dataset.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

# Final evidence paths for the scale dataset.
export EXT_RESULTS_DIR="$PROJECT_ROOT/results/scale"
export EXT_FEATURE_DIR="$PROJECT_ROOT/data/processed/scale"

# Regenerable work on a local disk.
export WORK_BASE="${LOCAL_WORK_ROOT:-/data/lilanqi/amr-work}/scale-attribution"

bash "$PROJECT_ROOT/bin/analysis/run_sourcetracker.sh"
