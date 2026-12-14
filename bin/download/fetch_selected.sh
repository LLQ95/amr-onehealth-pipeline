#!/bin/bash
# Download the selected multi-sector assemblies in batches and stage them
# under the extended raw directory. Batch archives are removed immediately.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

ACC_FILE=$1
mkdir -p "$EXT_RAW_DIR" "$EXT_INTERIM_DIR/download"
work="$EXT_INTERIM_DIR/download"
cd "$work"

activate_env "$ENV_DATASETS"

total=$(wc -l < "$ACC_FILE")
log "downloading $total selected assemblies in batches of $DOWNLOAD_BATCH_SIZE"
split -l "$DOWNLOAD_BATCH_SIZE" "$ACC_FILE" batch_

: > "$EXT_RAW_DIR/checksums.tsv"
index=0
for batch in batch_*; do
    accession_list=$(paste -sd, "$batch")
    archive="pkg_${index}.zip"
    datasets download genome accession "$accession_list" \
        --include genome --filename "$archive" --no-progressbar
    unzip -q "$archive" -d "ext_${index}"
    while read -r accession || [ -n "$accession" ]; do
        src=$(find "ext_${index}/ncbi_dataset/data/$accession" -name '*.fna' | head -1)
        cp "$src" "$EXT_RAW_DIR/$accession.fna"
        printf '%s\t%s\n' "$accession" "$(checksum "$EXT_RAW_DIR/$accession.fna")" \
            >> "$EXT_RAW_DIR/checksums.tsv"
    done < "$batch"
    rm -f "$archive"
    rm -rf "ext_${index}"
    log "batch $index staged"
    index=$((index + 1))
done

staged=$(wc -l < "$EXT_RAW_DIR/checksums.tsv")
log "staged $staged extended assemblies in $EXT_RAW_DIR"
conda deactivate
