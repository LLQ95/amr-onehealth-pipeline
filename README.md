# Reproducible AMR One Health Pipeline

A dry-lab pipeline that retrieves public bacterial genome assemblies, assigns
sequence types, detects resistance genes, and records every input and output
with a cryptographic checksum. The workflow is designed to be fully
reproducible and to remove intermediate files automatically.

## Overview

The pipeline answers a focused, reproducible question for a fixed set of
public *Escherichia coli* assemblies: which sequence type and which resistance
genes are present in each isolate? Random sampling is controlled by a fixed
seed, and the analysis uses a single, explicitly named MLST scheme so that
results do not depend on automatic scheme detection.

No wet-laboratory work is required. All inputs are downloaded from public
repositories and keep their original accessions.

## Repository layout

```
config/                pipeline parameters, including the fixed seed
bin/common/            logging, checksum and safe cleanup helpers
bin/download/          public assembly retrieval and checksum staging
bin/qc/                MLST typing with a fixed scheme
bin/amr/               resistance gene detection using CARD
bin/reporting/         table building and reproducibility manifest
workflow/              end-to-end entry point
env/                   environment notes (the version file is generated)
```

## Requirements

- A Linux host with [Conda](https://docs.conda.io/) or Mamba installed.
- The following Conda environments, each providing the named tool:
  - `ncbi_datasets`: NCBI `datasets` command-line client
  - `mlst_env`: `mlst`
  - `abricate`: `abricate` with the CARD database
- Python 3.9 or newer. The reporting scripts use only the standard library.

Environment names and paths are configured in `config/pipeline.conf`.

## Configuration

The project root is resolved from the location of `workflow/run_pipeline.sh`,
so the repository can be cloned or copied to any directory and run under any
account without editing hard-coded paths. `config/pipeline.conf` sets the
taxon identifier, the number of isolates, the fixed random seed, and the
Conda environments. If Conda is installed elsewhere, export `CONDA_BASE`
before running, for example `CONDA_BASE=/opt/conda bash workflow/run_pipeline.sh`.

## Running the pipeline

```bash
bash workflow/run_pipeline.sh
```

The driver creates the working directories, records the exact tool versions,
and runs the download, typing, detection, and reporting stages in order. An
exit trap removes the interim working directory even if a stage fails.

## Reproducibility

Reproducibility is enforced in four ways:

1. The random seed is fixed and passed to the sampling step through the
   environment.
2. MLST uses the named `ecoli_achtman_4` scheme instead of automatic
   detection, so tied scheme matches cannot change the result.
3. Every staged assembly and every output file is recorded with a SHA-256
   checksum in `results/reproducible/manifest.txt`.
4. The hash of the final analysis table is written to
   `results/reproducible/repro_hash.txt`, allowing independent runs to be
   compared directly.

To verify the workflow, run it twice from a clean state and confirm that both
reproducibility hashes are identical.

## Outputs

- `data/raw/isolates/`: immutable assemblies and their checksums
- `data/processed/features/`: MLST and CARD result tables
- `results/reproducible/analysis_table.tsv`: combined per-isolate summary
- `results/reproducible/manifest.txt`: versions, seed and checksums
- `results/reproducible/repro_hash.txt`: hash of the analysis table

## Data provenance

Inputs come from NCBI through the public `datasets` client and retain their
RefSeq accessions. The pipeline does not add experimental data or modify
results. Files in the interim directory are regenerated on every run and can
be deleted without affecting the evidence base.

## License

This project is released under the MIT License. See [LICENSE](LICENSE) for
details.
