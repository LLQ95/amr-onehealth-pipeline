#!/usr/bin/env python
"""Summarize SourceTracker2 mixing proportions across the human sinks."""
import argparse
import csv
import statistics


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    with open(args.input, newline="", encoding="utf-8") as fh:
        reader = csv.DictReader(fh, delimiter="\t")
        rows = list(reader)
        id_key = reader.fieldnames[0]
        source_names = [name for name in reader.fieldnames[1:]]

    values = {name: [] for name in source_names}
    per_sink = []
    for row in rows:
        per_sink.append((row[id_key], row))
        for name in source_names:
            values[name].append(float(row[name]))

    lines = []
    lines.append("source\tmean_proportion\tstd\tq025\tq975")
    for name in source_names:
        vals = values[name]
        ordered = sorted(vals)
        q025 = ordered[max(0, int(round(0.025 * (len(ordered) - 1))))]
        q975 = ordered[min(len(ordered) - 1,
                          int(round(0.975 * (len(ordered) - 1))))]
        lines.append("%s\t%.3f\t%.3f\t%.3f\t%.3f" % (
            name,
            statistics.mean(vals),
            statistics.stdev(vals) if len(vals) > 1 else 0.0,
            q025,
            q975,
        ))

    with open(args.output, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")

    print("\n".join(lines))


if __name__ == "__main__":
    main()
