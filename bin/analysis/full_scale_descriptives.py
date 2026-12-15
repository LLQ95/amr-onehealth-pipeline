#!/usr/bin/env python
"""Stratified descriptive statistics for the full-scale isolate table.

The extended table produced by build_extended_table.py is the single input.
All summaries are written as tab-separated files so they can be loaded again
by R or pandas without further parsing. Counts and proportions are reported
together, which keeps small strata interpretable.
"""
import argparse
import csv
import os
from collections import Counter, defaultdict


ST131 = "131"


def read_table(path):
    with open(path, newline="", encoding="utf-8") as fh:
        return list(csv.DictReader(fh, delimiter="\t"))


def write_rows(path, rows, fieldnames):
    with open(path, "w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames, delimiter="\t")
        writer.writeheader()
        writer.writerows(rows)


def safe_int(value):
    try:
        return int(value)
    except (TypeError, ValueError):
        return 0


def proportion(numerator, denominator):
    if denominator == 0:
        return ""
    return round(numerator / denominator, 4)


def mean(values):
    if not values:
        return ""
    return round(sum(values) / len(values), 4)


def median(values):
    if not values:
        return ""
    ordered = sorted(values)
    mid = len(ordered) // 2
    if len(ordered) % 2:
        return ordered[mid]
    return round((ordered[mid - 1] + ordered[mid]) / 2, 4)


def is_esbl(row):
    return row.get("esbl_marker", "").lower() == "yes"


def group_rows(rows, key):
    grouped = defaultdict(list)
    for row in rows:
        grouped[row.get(key, "") or "unknown"].append(row)
    return grouped


def stratum_summary(label, rows):
    n = len(rows)
    esbl = sum(1 for row in rows if is_esbl(row))
    st131 = sum(1 for row in rows if row.get("st", "") == ST131)
    gene_counts = [safe_int(row.get("amr_gene_count")) for row in rows]
    mobile = sum(
        1 for row in rows if row.get("predicted_mobility", "").lower() == "conjugative"
    )
    return {
        "stratum": label,
        "n": n,
        "esbl_n": esbl,
        "esbl_prop": proportion(esbl, n),
        "st131_n": st131,
        "st131_prop": proportion(st131, n),
        "amr_gene_mean": mean(gene_counts),
        "amr_gene_median": median(gene_counts),
        "conjugative_n": mobile,
        "conjugative_prop": proportion(mobile, n),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True, help="extended_table.tsv")
    parser.add_argument("--output-dir", required=True)
    args = parser.parse_args()

    os.makedirs(args.output_dir, exist_ok=True)
    rows = read_table(args.input)
    if not rows:
        raise SystemExit("no rows found in %s" % args.input)

    summary_fields = [
        "stratum", "n", "esbl_n", "esbl_prop", "st131_n", "st131_prop",
        "amr_gene_mean", "amr_gene_median", "conjugative_n",
        "conjugative_prop",
    ]

    overall = [stratum_summary("overall", rows)]
    sector_rows = [
        stratum_summary(sector, items)
        for sector, items in sorted(group_rows(rows, "sector").items())
    ]
    write_rows(
        os.path.join(args.output_dir, "summary_by_sector.tsv"),
        overall + sector_rows,
        summary_fields,
    )

    country_rows = [
        stratum_summary(country, items)
        for country, items in sorted(group_rows(rows, "country").items())
    ]
    write_rows(
        os.path.join(args.output_dir, "summary_by_country.tsv"),
        country_rows,
        summary_fields,
    )

    trend = []
    sector_year_groups = {}
    for sector, items in group_rows(rows, "sector").items():
        for year, sub in group_rows(items, "year").items():
            sector_year_groups[(sector, year)] = sub
    for (sector, year), items in sorted(sector_year_groups.items()):
        record = stratum_summary("%s|%s" % (sector, year), items)
        record["sector"] = sector
        record["year"] = year
        trend.append(record)
    write_rows(
        os.path.join(args.output_dir, "esbl_trend_sector_year.tsv"),
        trend,
        ["sector", "year"] + summary_fields,
    )

    st_counter = Counter(row.get("st", "") or "unknown" for row in rows)
    st_table = [
        {"st": st, "n": count, "prop": proportion(count, len(rows))}
        for st, count in st_counter.most_common()
    ]
    write_rows(
        os.path.join(args.output_dir, "st_distribution.tsv"),
        st_table,
        ["st", "n", "prop"],
    )

    mobility_counter = Counter(
        row.get("predicted_mobility", "") or "unknown" for row in rows
    )
    mobility_table = [
        {
            "mobility": label,
            "n": count,
            "prop": proportion(count, len(rows)),
            "esbl_n": sum(
                1
                for row in rows
                if (row.get("predicted_mobility", "") or "unknown") == label
                and is_esbl(row)
            ),
        }
        for label, count in mobility_counter.most_common()
    ]
    for record in mobility_table:
        record["esbl_within_mobility_prop"] = proportion(
            record["esbl_n"], record["n"]
        )
    write_rows(
        os.path.join(args.output_dir, "mobility_esbl_colocalization.tsv"),
        mobility_table,
        ["mobility", "n", "prop", "esbl_n", "esbl_within_mobility_prop"],
    )

    print("full-scale isolates: %d" % len(rows))
    for record in overall + sector_rows:
        print(
            "%s: n=%d ESBL=%s ST131=%s"
            % (
                record["stratum"],
                record["n"],
                record["esbl_prop"],
                record["st131_prop"],
            )
        )
    print("outputs written to %s" % args.output_dir)


if __name__ == "__main__":
    main()
