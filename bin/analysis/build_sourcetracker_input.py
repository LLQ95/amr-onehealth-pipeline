#!/usr/bin/env python
"""Build the BIOM feature table and mapping file for SourceTracker2.

Features combine detected resistance genes and plasmid replicon types.
Human-sector isolates are treated as sinks and the other sectors as sources.
"""
import argparse
import csv
import os

from biom import Table
from biom.util import biom_open


def read_genes(path):
    genes = set()
    with open(path, newline="", encoding="utf-8") as fh:
        for row in csv.DictReader(fh, delimiter="\t"):
            gene = row.get("GENE", "")
            if gene:
                genes.add(gene)
    return genes


def read_replicons(path):
    replicons = set()
    with open(path, newline="", encoding="utf-8") as fh:
        rows = list(csv.DictReader(fh, delimiter="\t"))
    if not rows:
        return replicons
    row = rows[0]
    raw = row.get("rep_type(s)", "") or row.get("rep_type", "")
    for item in raw.split(","):
        item = item.strip()
        if item and item not in ("None", "-", "NA"):
            replicons.add("rep:" + item)
    return replicons


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--extended-table", required=True)
    parser.add_argument("--feature-dir", required=True)
    parser.add_argument("--biom-out", required=True)
    parser.add_argument("--mapping-out", required=True)
    args = parser.parse_args()

    isolates = []
    with open(args.extended_table, newline="", encoding="utf-8") as fh:
        for row in csv.DictReader(fh, delimiter="\t"):
            isolates.append((row["accession"], row["sector"]))

    sample_features = {}
    all_features = set()
    for accession, sector in isolates:
        abr_path = os.path.join(args.feature_dir, "abricate", accession + ".tsv")
        mob_path = os.path.join(args.feature_dir, "mob", accession + ".tsv")
        features = read_genes(abr_path)
        if os.path.exists(mob_path):
            features |= read_replicons(mob_path)
        sample_features[accession] = features
        all_features |= features

    feature_ids = sorted(all_features)
    sample_ids = [acc for acc, _ in isolates]
    data = []
    for feature in feature_ids:
        data.append([
            1 if feature in sample_features[acc] else 0 for acc in sample_ids
        ])

    import numpy as np
    table = Table(
        np.array(data, dtype=float),
        observation_ids=feature_ids,
        sample_ids=sample_ids,
        type="OTU table",
    )
    with biom_open(args.biom_out, "w") as handle:
        table.to_hdf5(handle, "amr-onehealth")

    with open(args.mapping_out, "w", newline="", encoding="utf-8") as fh:
        writer = csv.writer(fh, delimiter="\t")
        writer.writerow(["#SampleID", "SourceSink", "Env"])
        for accession, sector in isolates:
            if sector == "human":
                writer.writerow([accession, "sink", "sink"])
            else:
                writer.writerow([accession, "source", sector])

    print("BIOM table: %d features x %d samples" % (
        len(feature_ids), len(sample_ids)))
    print("mapping written to %s" % args.mapping_out)


if __name__ == "__main__":
    main()
