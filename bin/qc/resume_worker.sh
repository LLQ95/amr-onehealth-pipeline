#!/bin/bash
# Resume worker: run only plasmid typing and mash sketch for one assembly.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

acc=$1
fna="$EXT_RAW_DIR/$acc.fna"
work="$EXT_INTERIM_DIR/resume/$acc"
mkdir -p "$work" "$EXT_FEATURE_DIR/mob" "$EXT_FEATURE_DIR/mash"

activate_env "$ENV_MOB"
mob_typer --infile "$fna" --out_file "$EXT_FEATURE_DIR/mob/$acc.tsv"
conda deactivate

mash sketch -o "$work/$acc" "$fna"
cp "$work/$acc.msh" "$EXT_FEATURE_DIR/mash/$acc.msh"
rm -rf "$work"
echo "resume finished $acc"
