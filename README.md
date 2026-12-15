# Reproducible AMR One Health Pipeline

A dry-lab pipeline that retrieves public bacterial genome assemblies, assigns
sequence types, detects resistance genes and plasmid markers, estimates
genome-wide distances, and attributes human isolates to non-human sectors.
Every input and output is recorded with a cryptographic checksum, and the
workflow removes intermediate files automatically.

## Overview

The pipeline has two layers. The core workflow answers a focused,
reproducible question for a fixed set of public *Escherichia coli*
assemblies: which sequence type and which resistance genes are present in
each isolate? The extended workflow adds a balanced, multi-sector design
covering human, livestock, companion-animal and environmental isolates, and
uses Bayesian source attribution to estimate the sector composition of the
human isolates.

Random sampling is controlled by a fixed seed, and MLST uses a single,
explicitly named scheme so that results do not depend on automatic scheme
detection. No wet-laboratory work is required. All inputs are downloaded
from public repositories and keep their original accessions.

## Repository layout

```
config/                pipeline parameters, including the fixed seed
bin/common/            logging, checksum, cleanup and concurrency helpers
bin/download/          public assembly retrieval, metadata parsing and selection
bin/qc/                per-isolate MLST, CARD, plasmid typing and Mash
bin/amr/               resistance gene detection using CARD
bin/analysis/          distance matrices, feature tables and source attribution
bin/reporting/         table building and reproducibility manifest
bin/trade/             UN Comtrade client, bilateral flow retrieval and network
workflow/              end-to-end entry points
r/                     R early-warning models, validation and figures
env/                   environment notes (the version file is generated)
```

## Requirements

- A Linux host with [Conda](https://docs.conda.io/) or Mamba installed.
- The following Conda environments, each providing the named tool:
  - `ncbi_datasets`: NCBI `datasets` command-line client
  - `mlst_env`: `mlst`
  - `abricate`: `abricate` with the CARD database
  - `mob_suite`: `mob_typer` for plasmid replicon and mobility typing
  - `sourcetraker`: SourceTracker2 with BIOM support
- `mash` is available on the base path for genome-wide distance sketches.
- Python 3.9 or newer. The reporting scripts use only the standard library.

Environment names and paths are configured in `config/pipeline.conf`.

## Configuration

The project root is resolved from the location of `workflow/run_pipeline.sh`,
so the repository can be cloned or copied to any directory and run under any
account without editing hard-coded paths. `config/pipeline.conf` sets the
taxon identifier, the sector sample sizes, the fixed random seed, and the
Conda environments. If Conda is installed elsewhere, export `CONDA_BASE`
before running, for example `CONDA_BASE=/opt/conda bash workflow/run_pipeline.sh`.

## Running the core pipeline

```bash
bash workflow/run_pipeline.sh
```

The driver creates the working directories, records the exact tool versions,
and runs the download, typing, detection, and reporting stages in order. An
exit trap removes the interim working directory even if a stage fails.

## Running the extended multi-sector workflow

```bash
bash workflow/run_extended.sh        # full run, including download
bash workflow/resume_extended.sh     # reuse existing assemblies and recompute
```

The extended workflow queries complete *E. coli* assemblies, parses the
reported host and isolation source, classifies each isolate into one of four
sectors, and selects a fixed number of isolates per sector with the same
seed. Each isolate is then typed with MLST, screened with CARD and
`mob_typer`, and sketched with Mash.

Source attribution uses a presence/absence feature table of resistance genes
and plasmid replicons. Human isolates are treated as sinks and the other
sectors as sources. SourceTracker2 estimates the mean proportion and
standard deviation of each source for every human sink, and
`bin/analysis/summarize_attribution.py` aggregates the results. The output
is an association estimate, not proof of direct transmission, because the
selected features are shared across sectors.

## Time-aware scheduling

`bin/common/parallel_pool.sh` re-evaluates the allowed concurrency before
starting every worker. The helper returns the full core count between
00:00 and 08:00 and a capped count at other times, so a long job that crosses
the boundary expands overnight and contracts automatically in the morning.
The cap and the night window are set in `config/pipeline.conf`.

`workflow/scale_up.sh` demonstrates a larger run by overriding the raw,
feature and interim directories, which keeps scale-up outputs separate from
the demonstration data. It can be submitted through `at` or `cron` so that
the high-concurrency phase starts at midnight.

## Full-scale downstream analysis

The full-scale run processes 16,200 public *E. coli* assemblies. Once the
per-isolate workflow has produced the all-pair Mash matrix and the extended
table, `workflow/run_full_downstream.sh` runs the verification and analysis
stages in order. It first calls `bin/qc/verify_full_scale.sh`, which checks
that every accession has non-empty MLST, CARD, plasmid and Mash files and
reports the matrix dimensions. It then builds the extended table if it is
absent, runs the stratified descriptive statistics, and reruns the trade
versus genomic distance association on the full sample.

`bin/analysis/full_scale_descriptives.py` reports ESBL and ST131 proportions,
the distribution of resistance gene counts and conjugative plasmid mobility
by sector, country and sector-year, together with the sequence-type and
mobility-ESBL colocalization tables. The trade association reuses
`bin/analysis/trade_amr_link.py`, which aggregates Mash distances to
undirected country pairs, merges them with the aggregated Comtrade edges, and
reports the Mann-Whitney comparison, the trade regression, the within-trade
Spearman correlation and permutation Mantel tests on square country matrices.
Country names are mapped to ISO alpha-3 before merging. All paths accept
environment overrides, so the same driver runs unchanged against the
full-scale directory layout.

`workflow/schedule_downstream.sh` waits for a running full-scale process to
exit, confirms that the matrix and extended table are present, and only then
launches the downstream driver. Started under `setsid`, it keeps the
end-to-end run independent of the SSH session and writes a timestamped log to
`logs/downstream_wait.log`. The current `full_scale.sh` also calls the
downstream driver as its final stage, so a fresh checkout reproduces the whole
chain from a single entry point.

## Digital early-warning analysis in R

The `r/` directory contains a separate, population-level analysis that turns
public EARS-Net surveillance into a validated early-warning workflow. The
scripts build the country-year dataset, fit beta-binomial hierarchical
models, run rolling-origin temporal validation and leave-one-country-out
spatial validation, derive alert thresholds and decision-curve net benefit,
and render journal-style vector figures. The scripts numbered `01` to `05`
use the original six-year panel, while `10` onward use the extended
eight-year panel and write to a separate output directory so the two sets of
results remain independently reproducible.

The extended scripts cover the full modelling and decision workflow.
Scripts `15` and `16` test the incremental value of ESVAC veterinary sales
and EFSA animal resistance against the autoregressive baseline. Script `17`
builds a geographic spatial network and `18` benchmarks all candidate
models. Script `19` runs an autoregressive specification diagnostic, and
`20` measures the empirical coverage of beta-binomial prediction intervals.
Scripts `21` and `22` analyse cross-sector genomic links from Mash
distances and the sector distribution of ESBL genes and plasmid replicons,
with a permutation test. Script `23` evaluates resource-constrained
prioritisation, `24` profiles the high-risk ST131 lineage, and `25` tests
sensitivity to the event definition.

Create an isolated R environment with the required packages. The
conda-forge binaries avoid source compilation and keep the TMB dependency
aligned.

```bash
mamba create -y -p ./envs/amr_r -c conda-forge \
  r-base r-glmmtmb r-data.table r-ggplot2 r-lme4 r-dplyr r-tidyr \
  r-readr r-scales r-proc r-svglite
```

Run the extended analysis from the project root. Paths are resolved from
environment variables, with the same portable defaults used by the shell
workflow.

```bash
export AMR_DATA_DIR=data/earsnet
export AMR_OUT_DIR=results/r_output
RSCRIPT=./envs/amr_r/bin/Rscript
for s in r/10_*.R r/11_*.R r/12_*.R r/13_*.R r/14_*.R r/15_*.R \
         r/16_*.R r/17_*.R r/18_*.R r/19_*.R r/20_*.R r/21_*.R \
         r/22_*.R r/23_*.R r/24_*.R r/25_*.R; do
  "$RSCRIPT" "$s"
done
```

The analysis is honest about baseline strength. Across rolling origins the
naive prior-year forecast is the most stable one-year comparator, while an
unconstrained linear trend over-estimates future resistance; the
leave-one-country-out results likewise favour shrinkage to the global mean
for regions without local history. The autoregressive diagnostic attributes
this to the strong serial correlation and the shrinkage introduced by the
logit link, not to the implementation. Neither human ESAC consumption, ESVAC
veterinary sales, EFSA animal resistance nor a simple geographic spatial
network improves the one-step forecast, and the animal-human ecological
correlation is weak.

The genomic analyses give a complementary picture. Close Mash pairs and
common sequence types are concentrated within sectors, while ESBL genes and
plasmid replicons span more sectors, consistent with horizontal transfer
rather than clonal spread across sectors. Under a fixed investigation budget,
ranking countries by alert probability detects more true rises than random
or ranking by the previous resistance level, and this advantage holds across
event-definition percentiles. The high-risk ST131 lineage appears in several
sectors together with conjugative elements, although public-database sampling
bias prevents a reservoir claim. These findings set the modelling constraints
for the full study, pointing to finer spatial and temporal resolution,
real travel or trade flows and isolate-level genomic linkage rather than
coarser aggregate covariates.

## Animal-source food trade network

The `bin/trade/` module builds a directed, weighted network of bilateral trade
in live animals and meat, which provides an empirical food-supply exposure
measure for the AMR association analysis. Data come from the UN Comtrade API.
When `COMTRADE_API_KEY` is set the client calls the authenticated endpoint and
sends the key through the `Ocp-Apim-Subscription-Key` header; without a key it
uses the public preview endpoint. The key is read from the environment and is
never written to the repository.

The commodity set, years, import flow and focus reporters are configured in
`config/trade.conf`. The default set covers live swine, live poultry, fresh and
frozen beef, pork and poultry meat from 2020 onward, with twenty focus
reporters while partners remain global. Import flows run from the partner to
the reporter, so an edge describes food entering a country. Reference tables
supply the M49 to ISO3 mapping, and aggregate partners such as the World total
and regional groupings are removed.

```bash
# Public preview mode, or authenticated mode after exporting the key.
export COMTRADE_API_KEY=your_key_here   # optional
bash workflow/run_trade_network.sh
```

The retrieval writes each reporter, year and commodity combination immediately
and resumes after an interruption, retrying rate-limit responses with the
server-supplied delay. Authenticated records split one flow across customs
procedures, modes of transport and a second partner, so only the C00 total
customs row with mode of transport zero and no second partner is kept to avoid
double counting. The network builder writes the full edge list with the year
and commodity dimensions, an aggregate edge list, a node table with import and
export exposure, and network statistics. The R script `r/32_trade_network.R`
adds igraph centrality measures, including weighted degree, betweenness and
PageRank, and renders an SVG figure. PageRank is used rather than directed
eigenvector centrality because partner nodes with only outgoing edges collapse
the directed eigenvector to zero.

With the reference key used during development, seventeen of the twenty
configured reporters return data and the resulting network contains 111 nodes
and 675 directed edges. Three reporters, France, India and Switzerland, return
no rows even for the total merchandise heading, which reflects an access limit
for that key rather than a query error; the analysis keeps the seventeen
reporters and records the boundary explicitly.

## Reproducibility

Reproducibility is enforced in four ways:

1. The random seed is fixed and passed to the sampling step through the
   environment.
2. MLST uses the named `ecoli_achtman_4` scheme instead of automatic
   detection, so tied scheme matches cannot change the result.
3. Every staged assembly and every output file is recorded with a SHA-256
   checksum in the reproducibility manifest.
4. The hash of each final analysis table is written alongside the table,
   allowing independent runs to be compared directly.

To verify the workflow, run it twice from a clean state and confirm that both
reproducibility hashes are identical.

## Outputs

- `data/raw/`: immutable assemblies and their checksums
- `data/processed/`: per-isolate MLST, CARD, plasmid and Mash results
- `results/reproducible/`: core analysis table, manifest and hash
- `results/extended/extended_table.tsv`: combined per-isolate multi-sector table
- `results/extended/mash_dist.tsv`: pairwise Mash distance matrix
- `results/extended/sourcetracker/`: mixing proportions and attribution summary
- `results/r_output_extended/`: validation tables, alert metrics, decision
  curves and SVG figures from the eight-year R analysis
- `results/trade/`: trade edge and node tables, aggregate network, network
  statistics, and R centrality and SVG figure from the Comtrade analysis

## Data provenance

Inputs come from NCBI through the public `datasets` client and retain their
RefSeq accessions. The pipeline does not add experimental data or modify
results. Files in the interim directory are regenerated on every run and can
be deleted without affecting the evidence base.

## License

This project is released under the MIT License. See [LICENSE](LICENSE) for
details.
