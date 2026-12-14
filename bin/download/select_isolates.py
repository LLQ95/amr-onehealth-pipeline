#!/usr/bin/env python
"""Select a balanced, reproducible set of isolates across One Health sectors."""
import argparse
import csv
import random


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--metadata", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--per-sector", type=int, default=25)
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument(
        "--sectors",
        default="human,livestock,environment,companion",
    )
    args = parser.parse_args()

    wanted = set(args.sectors.split(","))
    grouped = {}
    with open(args.metadata, newline="", encoding="utf-8") as fh:
        for row in csv.DictReader(fh, delimiter="\t"):
            if row["sector"] not in wanted:
                continue
            grouped.setdefault(row["sector"], []).append(row)

    rng = random.Random(args.seed)
    chosen = []
    for sector, rows in grouped.items():
        # Prefer records with both year and country, then shuffle deterministically.
        rows.sort(
            key=lambda r: (
                0 if (r["year"] and r["country"]) else 1,
                r["accession"],
            )
        )
        rng.shuffle(rows)
        picked = rows[: args.per_sector]
        chosen.extend(picked)
        print("%s: %d available, selected %d" % (sector, len(rows), len(picked)))

    accessions = sorted(row["accession"] for row in chosen)
    with open(args.output, "w", encoding="utf-8") as fh:
        for accession in accessions:
            fh.write(accession + "\n")
    print("total selected: %d" % len(accessions))


if __name__ == "__main__":
    main()
