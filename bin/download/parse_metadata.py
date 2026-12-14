#!/usr/bin/env python
"""Parse NCBI genome summary JSON into a tabular One Health metadata table.

Each assembly is assigned to a sector using host and isolation-source terms.
Only standard-library modules are used so the script runs inside a minimal
Conda environment.
"""
import argparse
import csv
import json
import re
import sys

BAD_VALUES = {
    "",
    "not applicable",
    "missing",
    "not collected",
    "na",
    "n/a",
    "restricted access",
}

LIVESTOCK_TERMS = (
    "gallus", "chicken", "poultry", "pig", "swine", "porcine", "cattle",
    "bovine", "cow", "sheep", "ovine", "goat", "duck", "fowl", "turkey",
    "livestock", "hen",
)
COMPANION_TERMS = (
    "canis", "dog", "felis", "cat", "equus", "horse", "companion",
)
ENVIRONMENT_TERMS = (
    "water", "wastewater", "sewage", "river", "environment", "effluent",
    "manure", "soil", "sludge", "lake", "stream",
)


def attribute(report, name):
    biosample = report.get("assembly_info", {}).get("biosample", {})
    for item in biosample.get("attributes", []):
        if item.get("name") == name:
            return (item.get("value") or "").strip()
    return ""


def clean(value):
    value = (value or "").strip()
    if value.lower() in BAD_VALUES:
        return ""
    return value


def extract_year(value):
    match = re.search(r"(19|20)\d{2}", value or "")
    return match.group(0) if match else ""


def classify_sector(host, source):
    host_l = host.lower()
    source_l = source.lower()
    if "homo sapiens" in host_l:
        return "human"
    if any(term in host_l for term in LIVESTOCK_TERMS):
        return "livestock"
    if any(term in host_l for term in COMPANION_TERMS):
        return "companion"
    if any(term in source_l for term in ENVIRONMENT_TERMS) or any(
        term in host_l for term in ENVIRONMENT_TERMS
    ):
        return "environment"
    if host_l:
        return "other_animal"
    return "unknown"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    with open(args.input, encoding="utf-8") as fh:
        data = json.load(fh)
    reports = data.get("reports", [])

    rows = []
    for report in reports:
        accession = report.get("accession", "")
        host = clean(attribute(report, "host"))
        geo = clean(attribute(report, "geo_loc_name"))
        raw_date = attribute(report, "collection_date")
        year = extract_year(raw_date)
        iso_source = clean(
            attribute(report, "isolation_source")
            or attribute(report, "env_medium")
        )
        stats = report.get("assembly_stats", {})
        length = stats.get("total_sequence_length", "")
        checkm = report.get("checkm_info", {})
        completeness = checkm.get("completeness", "")
        contamination = checkm.get("contamination", "")
        sector = classify_sector(host, iso_source)
        country = geo.split(":")[0].strip() if geo else ""
        rows.append(
            {
                "accession": accession,
                "sector": sector,
                "host": host,
                "country": country,
                "geo_loc_name": geo,
                "year": year,
                "isolation_source": iso_source,
                "seq_length": length,
                "completeness": completeness,
                "contamination": contamination,
            }
        )

    fieldnames = [
        "accession", "sector", "host", "country", "geo_loc_name", "year",
        "isolation_source", "seq_length", "completeness", "contamination",
    ]
    with open(args.output, "w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames, delimiter="\t")
        writer.writeheader()
        writer.writerows(rows)

    counts = {}
    for row in rows:
        counts[row["sector"]] = counts.get(row["sector"], 0) + 1
    sys.stderr.write("parsed %d assemblies\n" % len(rows))
    for sector in sorted(counts):
        sys.stderr.write("  %s: %d\n" % (sector, counts[sector]))


if __name__ == "__main__":
    main()
