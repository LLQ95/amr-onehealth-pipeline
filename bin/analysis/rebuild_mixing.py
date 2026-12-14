#!/usr/bin/env python
"""Rebuild mixing_proportions.txt from per-sink SourceTracker2 output files.

SourceTracker2 writes one file per sink with one draw on each line. If the
combined table is missing after a run, this script averages the draws for each
sink and writes the same tab-separated table that the Gibbs command would have
produced, so the downstream summary can still run.
"""
import argparse
import csv
import glob
import os

SOURCE_NAMES = ["companion", "environment", "livestock", "Unknown"]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sink-dir", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    rows = []
    for path in sorted(glob.glob(os.path.join(args.sink_dir, "*.txt"))):
        sample_id = os.path.splitext(os.path.basename(path))[0]
        draws = []
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if line:
                    draws.append([float(x) for x in line.split("\t")])
        if not draws:
            continue
        means = [sum(draw[k] for draw in draws) / len(draws)
                 for k in range(len(SOURCE_NAMES))]
        rows.append([sample_id] + means)

    with open(args.output, "w", newline="", encoding="utf-8") as fh:
        writer = csv.writer(fh, delimiter="\t")
        writer.writerow(["SampleID"] + SOURCE_NAMES)
        writer.writerows(rows)
    print("rebuilt %s with %d sinks" % (args.output, len(rows)))


if __name__ == "__main__":
    main()
