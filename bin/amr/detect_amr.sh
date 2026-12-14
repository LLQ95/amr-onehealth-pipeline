#!/bin/bash
# Detect resistance genes with the CARD database and build a per-isolate summary.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

mkdir -p "$PROCESSED_DIR"
activate_env "$ENV_ABRICATE"

log "running abricate with CARD"
abricate --db card "$RAW_DIR"/*.fna > "$PROCESSED_DIR/abricate_card.tsv"
abricate --summary "$PROCESSED_DIR/abricate_card.tsv" \
    > "$PROCESSED_DIR/abricate_summary.tsv"
log "AMR outputs written to $PROCESSED_DIR"
conda deactivate
