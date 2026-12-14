#!/bin/bash
# Download selected assemblies in batches, staging them under the raw
# directory. Batch archives are removed immediately. Already staged
# assemblies are skipped so the workflow can resume after interruption.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

ACC_FILE=$1
mkdir -p "$EXT_RAW_DIR" "$EXT_INTERIM_DIR/download"
total=$(grep -c . "$ACC_FILE")

missing=0
while read -r acc || [ -n "$acc" ]; do
    [ -s "$EXT_RAW_DIR/$acc.fna" ] || missing=$((missing + 1))
done < "$ACC_FILE"

if [ "$missing" -eq 0 ]; then
    log "all $total assemblies already staged; skipping download"
else
    log "$missing of $total assemblies missing; starting download"
    work="$EXT_INTERIM_DIR/download"
    cd "$work"
    activate_env "$ENV_DATASETS"
    split -l "$DOWNLOAD_BATCH_SIZE" "$ACC_FILE" batch_

    index=0
    for batch in batch_*; do
        accession_list=$(paste -sd, "$batch")
        archive="pkg_${index}.zip"

        dl_attempt=1
        while [ "$dl_attempt" -le 6 ]; do
            rm -f "$archive"
            if datasets download genome accession "$accession_list" \
                --include genome --filename "$archive" --no-progressbar \
                && [ -s "$archive" ]; then
                break
            fi
            log "download attempt $dl_attempt/6 for batch $index failed"
            sleep $((dl_attempt * 5))
            dl_attempt=$((dl_attempt + 1))
        done
        [ -s "$archive" ] || { log "batch $index download failed permanently"; exit 1; }

        unzip -q "$archive" -d "ext_${index}"
        while read -r accession || [ -n "$accession" ]; do
            if [ ! -s "$EXT_RAW_DIR/$accession.fna" ]; then
                src=$(find "ext_${index}/ncbi_dataset/data/$accession" -name '*.fna' | head -1)
                cp "$src" "$EXT_RAW_DIR/$accession.fna"
            fi
        done < "$batch"
        rm -f "$archive"
        rm -rf "ext_${index}"
        log "batch $index processed"
        index=$((index + 1))
    done
    conda deactivate
fi

# Rebuild the checksum table so it always covers the complete staged set.
: > "$EXT_RAW_DIR/checksums.tsv"
while read -r acc || [ -n "$acc" ]; do
    printf '%s\t%s\n' "$acc" "$(checksum "$EXT_RAW_DIR/$acc.fna")" \
        >> "$EXT_RAW_DIR/checksums.tsv"
done < "$ACC_FILE"
staged=$(wc -l < "$EXT_RAW_DIR/checksums.tsv")
log "checksum table covers $staged assemblies in $EXT_RAW_DIR"
