#!/bin/bash
# Run all per-isolate analyses for one assembly. Heavy work happens in the
# local work directory so transient NFS timeouts cannot interrupt the tools.
# Final files are published to the feature directory with retries. Output
# names are accession-specific, so parallel workers never share a file.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

acc=$1
raw_base="${RAW_BASE:-$EXT_RAW_DIR}"
feat_base="${FEAT_BASE:-$EXT_FEATURE_DIR}"
work_base="${WORK_BASE:-$EXT_INTERIM_DIR}"
fna="$raw_base/$acc.fna"

mlst_out="$feat_base/mlst/$acc.tsv"
abr_out="$feat_base/abricate/$acc.tsv"
mob_out="$feat_base/mob/$acc.tsv"
mash_out="$feat_base/mash/$acc.msh"

# Resume support: skip when every expected output is already published.
if [ -s "$mlst_out" ] && [ -s "$abr_out" ] \
    && [ -s "$mob_out" ] && [ -s "$mash_out" ]; then
    echo "skipping $acc (all outputs present)"
    exit 0
fi

work="$work_base/per_isolate/$acc"
mkdir -p "$work" "$feat_base/mlst" "$feat_base/abricate" \
    "$feat_base/mob" "$feat_base/mash"

activate_env "$ENV_MLST"
mlst --scheme ecoli_achtman_4 "$fna" > "$work/mlst.tsv"
conda deactivate

activate_env "$ENV_ABRICATE"
abricate --db card "$fna" > "$work/abricate.tsv"
conda deactivate

activate_env "$ENV_MOB"
mob_typer --infile "$fna" --out_file "$work/mob.tsv"
conda deactivate

# mash is available on the base PATH after deactivation.
mash sketch -o "$work/$acc" "$fna"

# Publish final results to the (possibly NFS) feature directory with retries.
retry 6 5 cp "$work/mlst.tsv" "$mlst_out"
retry 6 5 cp "$work/abricate.tsv" "$abr_out"
retry 6 5 cp "$work/mob.tsv" "$mob_out"
retry 6 5 cp "$work/$acc.msh" "$mash_out"

rm -rf "$work"
echo "finished $acc"
