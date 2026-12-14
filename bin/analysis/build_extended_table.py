#!/usr/bin/env python
"""Merge per-isolate MLST, CARD and plasmid results with One Health metadata."""
import argparse
import csv
import os


def read_tsv(path):
    rows = []
    with open(path, newline="", encoding="utf-8") as fh:
        reader = csv.DictReader(fh, delimiter="\t")
        for row in reader:
            rows.append(row)
    return rows


def parse_mlst(path):
    # mlst writes a headerless TSV: file, scheme, ST, then the seven alleles.
    # csv.reader is required because DictReader would treat the single data
    # row as the header and return no records.
    with open(path, newline="", encoding="utf-8") as fh:
        reader = csv.reader(fh, delimiter="\t")
        for row in reader:
            if len(row) > 2:
                return row[2]
    return ""


def is_esbl(gene):
    # CARD names may or may not carry the "bla" prefix (e.g. CTX-M-15 or
    # blaCTX-M-15). CTX-M enzymes are treated as a reliable ESBL marker.
    name = gene.lower()
    if name.startswith("bla"):
        name = name[3:]
    return name.startswith("ctx-m")


def parse_abricate(path):
    rows = read_tsv(path)
    unique = sorted({row.get("GENE", "") for row in rows if row.get("GENE", "")})
    esbl = sorted(g for g in unique if is_esbl(g))
    return {
        "amr_gene_count": len(unique),
        "esbl_marker": "yes" if esbl else "no",
        "esbl_genes": ";".join(esbl),
    }


def first_present(row, candidates):
    for key in candidates:
        if key in row and row[key] not in ("-", "", "NA", "None", "none"):
            return row[key]
    return ""


def parse_mob(path):
    rows = read_tsv(path)
    if not rows:
        return {"rep_types": "", "relaxase": "", "mobility": ""}
    row = rows[0]
    return {
        "rep_types": first_present(row, ["rep_type", "rep_type(s)"]),
        "relaxase": first_present(
            row, ["relaxase_type", "relaxase_type(s)"]
        ),
        "mobility": first_present(row, ["predicted_mobility", "mobility"]),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--metadata", required=True)
    parser.add_argument("--feature-dir", required=True)
    parser.add_argument("--accessions", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    with open(args.metadata, newline="", encoding="utf-8") as fh:
        meta = {row["accession"]: row for row in csv.DictReader(fh, delimiter="\t")}

    with open(args.accessions, encoding="utf-8") as fh:
        accessions = [line.strip() for line in fh if line.strip()]

    output_rows = []
    for acc in accessions:
        info = meta.get(acc, {})
        mlst_path = os.path.join(args.feature_dir, "mlst", acc + ".tsv")
        abr_path = os.path.join(args.feature_dir, "abricate", acc + ".tsv")
        mob_path = os.path.join(args.feature_dir, "mob", acc + ".tsv")

        st = parse_mlst(mlst_path) if os.path.exists(mlst_path) else ""
        abr = (
            parse_abricate(abr_path)
            if os.path.exists(abr_path)
            else {"amr_gene_count": 0, "esbl_marker": "no", "esbl_genes": ""}
        )
        mob = parse_mob(mob_path) if os.path.exists(mob_path) else {
            "rep_types": "", "relaxase": "", "mobility": ""
        }

        output_rows.append(
            {
                "accession": acc,
                "sector": info.get("sector", ""),
                "host": info.get("host", ""),
                "country": info.get("country", ""),
                "year": info.get("year", ""),
                "isolation_source": info.get("isolation_source", ""),
                "st": st,
                "amr_gene_count": abr["amr_gene_count"],
                "esbl_marker": abr["esbl_marker"],
                "esbl_genes": abr["esbl_genes"],
                "plasmid_rep_types": mob["rep_types"],
                "relaxase_types": mob["relaxase"],
                "predicted_mobility": mob["mobility"],
            }
        )

    fieldnames = list(output_rows[0].keys())
    with open(args.output, "w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames, delimiter="\t")
        writer.writeheader()
        writer.writerows(output_rows)
    print("extended table written: %d isolates -> %s" % (len(output_rows), args.output))


if __name__ == "__main__":
    main()
