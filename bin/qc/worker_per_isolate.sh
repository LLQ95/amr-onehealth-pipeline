#!/bin/bash
# Run all per-isolate analyses for one assembly. Outputs use accession-specific
# file names so parallel workers never write the same file. The base directories
# can be overridden with RAW_BASE, FEAT_BASE and WORK_BASE environment variables.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

acc=$1
raw_base="${RAW_BASE:-$EXT_RAW_DIR}"
feat_base="${FEAT_BASE:-$EXT_FEATURE_DIR}"
interim_base="${WORK_BASE:-$EXT_INTERIM_DIR}"
fna="$raw_base/$acc.fna"
work="$interim_base/per_isolate/$acc"
mkdir -p "$work" \
    "$feat_base/mlst" "$feat_base/abricate" \
    "$feat_base/mob" "$feat_base/mash"

activate_env "$ENV_MLST"
mlst --scheme ecoli_achtman_4 "$fna" > "$feat_base/mlst/$acc.tsv"
conda deactivate

activate_env "$ENV_ABRICATE"
abricate --db card "$fna" > "$feat_base/abricate/$acc.tsv"
conda deactivate

activate_env "$ENV_MOB"
mob_typer --infile "$fna" --out_file "$feat_base/mob/$acc.tsv"
conda deactivate

# mash is available on the base PATH after deactivation.
mash sketch -o "$work/$acc" "$fna"
cp "$work/$acc.msh" "$feat_base/mash/$acc.msh"

rm -rf "$work"
echo "finished $acc"
