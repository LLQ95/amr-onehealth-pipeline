#!/usr/bin/env python3
"""Combine MLST and CARD outputs into one analysis table.

The script uses only the Python standard library so it can run in the base
environment without extra packages.
"""

import csv
import os
from collections import defaultdict

PROJECT_ROOT = os.environ["PROJECT_ROOT"]
PROCESSED_DIR = os.path.join(
    PROJECT_ROOT, "data", "processed", "features")
RESULTS_DIR = os.path.join(
    PROJECT_ROOT, "results", "reproducible")
os.makedirs(RESULTS_DIR, exist_ok=True)


def accession_from_path(path):
    return os.path.splitext(os.path.basename(path))[0]


# MLST: file, scheme, ST, allele columns
mlst = {}
with open(os.path.join(PROCESSED_DIR, "mlst.tsv"), newline="") as fh:
    for row in csv.reader(fh, delimiter="\t"):
        if not row:
            continue
        accession = accession_from_path(row[0])
        mlst[accession] = {"scheme": row[1], "st": row[2]}

# CARD: one row per detected gene
gene_counts = defaultdict(int)
esbl_hits = defaultdict(set)
with open(os.path.join(PROCESSED_DIR, "abricate_card.tsv"), newline="") as fh:
    reader = csv.DictReader(fh, delimiter="\t")
    for row in reader:
        accession = accession_from_path(row["#FILE"])
        gene = row["GENE"]
        gene_counts[accession] += 1
        upper_gene = gene.upper()
        if upper_gene.startswith(("BLACTX-M", "BLASHV", "BLATEM")):
            esbl_hits[accession].add(gene)

output = os.path.join(RESULTS_DIR, "analysis_table.tsv")
with open(output, "w", newline="") as fh:
    writer = csv.writer(fh, delimiter="\t")
    writer.writerow([
        "accession", "mlst_scheme", "st", "amr_gene_count",
        "esbl_marker", "esbl_genes"])
    for accession in sorted(mlst):
        writer.writerow([
            accession,
            mlst[accession]["scheme"],
            mlst[accession]["st"],
            gene_counts.get(accession, 0),
            "yes" if esbl_hits.get(accession) else "no",
            ";".join(sorted(esbl_hits.get(accession, set()))),
        ])

print("analysis table written to %s (%d isolates)" % (output, len(mlst)))
