#!/bin/bash
# Source attribution entry point for the 1,200-isolate scale dataset.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

export EXT_RESULTS_DIR="$PROJECT_ROOT/results/scale1200"
export EXT_FEATURE_DIR="$PROJECT_ROOT/data/processed/scale1200"
export WORK_BASE="${LOCAL_WORK_ROOT:-/data/lilanqi/amr-work}/scale1200-attribution"

bash "$PROJECT_ROOT/bin/analysis/run_sourcetracker.sh"
