#!/bin/bash
# Fetch a fixed-size set of public E. coli assemblies and stage them in raw/.
set -euo pipefail

source "$PROJECT_ROOT/config/pipeline.conf"
source "$PROJECT_ROOT/bin/common/utils.sh"

mkdir -p "$RAW_DIR" "$INTERIM_DIR"
cd "$INTERIM_DIR"

activate_env "$ENV_DATASETS"

log "querying NCBI summaries (taxon $TAXON_ID)"
datasets summary genome taxon "$TAXON_ID" \
    --assembly-level "$ASSEMBLY_LEVEL" \
    --released-after "$RELEASED_AFTER" \
    --as-json-lines --limit "$SUMMARY_LIMIT" > summaries.jsonl

export RANDOM_SEED MAX_ISOLATES
python - <<'PY'
import json
import os
import random

with open("summaries.jsonl") as fh:
    candidates = []
    for line in fh:
        line = line.strip()
        if line:
            record = json.loads(line)
            accession = record.get("accession")
            if accession:
                candidates.append(accession)

random.seed(int(os.environ["RANDOM_SEED"]))
selected = sorted(random.sample(
    candidates,
    min(int(os.environ["MAX_ISOLATES"]), len(candidates))))
with open("selected.txt", "w") as fh:
    fh.write("\n".join(selected) + "\n")
print("selected %d of %d candidates" % (len(selected), len(candidates)))
PY

ACC_LIST=$(paste -sd, selected.txt)
log "downloading accessions: $ACC_LIST"
datasets download genome accession "$ACC_LIST" --include genome \
    --filename package.zip --no-progressbar
unzip -q package.zip -d extracted

# Standardise raw file names and record a checksum for each assembly.
: > "$RAW_DIR/checksums.tsv"
while read -r accession || [ -n "$accession" ]; do
    src=$(find "extracted/ncbi_dataset/data/$accession" -name '*.fna' | head -1)
    cp "$src" "$RAW_DIR/$accession.fna"
    echo -e "$accession\t$(checksum "$RAW_DIR/$accession.fna")" >> "$RAW_DIR/checksums.tsv"
done < selected.txt

log "staged $(wc -l < selected.txt) assemblies in $RAW_DIR"
conda deactivate
