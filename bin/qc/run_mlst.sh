#!/bin/bash
# Run MLST on every staged assembly and keep the typing table.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

mkdir -p "$PROCESSED_DIR"
activate_env "$ENV_MLST"

log "running MLST with the fixed E. coli Achtman scheme"
mlst --scheme ecoli_achtman_4 "$RAW_DIR"/*.fna > "$PROCESSED_DIR/mlst.tsv"
log "MLST table written to $PROCESSED_DIR/mlst.tsv"
conda deactivate
