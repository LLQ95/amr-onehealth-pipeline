#!/bin/bash
# Verify that every full-scale isolate has the four expected feature files
# and report the matrix and table dimensions. Missing or empty files are
# listed explicitly so the worker pool can be rerun to fill the gaps.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# This script lives in bin/qc/, so the project root is two levels above it.
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
export PROJECT_ROOT

# shellcheck disable=SC1091
source "$PROJECT_ROOT/config/pipeline.conf"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/bin/common/utils.sh"

accessions="${1:?accession list required}"
feature_dir="${EXT_FEATURE_DIR}"
missing=0
total=0

while IFS= read -r acc; do
    [ -n "$acc" ] || continue
    total=$((total + 1))
    for kind in mlst:tsv abricate:tsv mob:tsv mash:msh; do
        subdir="${kind%%:*}"
        suffix="${kind##*:}"
        path="$feature_dir/$subdir/$acc.$suffix"
        if [ ! -s "$path" ]; then
            echo "missing $subdir for $acc"
            missing=$((missing + 1))
        fi
    done
done < "$accessions"

echo "isolates checked: $total"
echo "missing feature files: $missing"

matrix="$EXT_RESULTS_DIR/mash_dist.tsv"
if [ -s "$matrix" ]; then
    echo "mash matrix rows: $(wc -l < "$matrix")"
    echo "mash matrix size: $(du -h "$matrix" | cut -f1)"
else
    echo "mash matrix not found: $matrix"
fi

extended="$EXT_RESULTS_DIR/extended_table.tsv"
if [ -s "$extended" ]; then
    echo "extended table rows (including header): $(wc -l < "$extended")"
else
    echo "extended table not found: $extended"
fi
