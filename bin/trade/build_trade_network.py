"""Build a directed, weighted trade network from fetched Comtrade records.

Import flows run from the partner (source) to the reporter (target). The full
edge list keeps the year and commodity dimensions, while an aggregate network
sums trade across commodities and years. Node and edge tables plus a small set
of network statistics are written for downstream AMR association analysis.
"""
import argparse
import json
import os

import pandas as pd


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--raw-in", required=True)
    parser.add_argument("--out-dir", required=True)
    args = parser.parse_args()
    os.makedirs(args.out_dir, exist_ok=True)

    rows = []
    with open(args.raw_in, encoding="utf-8") as handle:
        for line in handle:
            rows.append(json.loads(line))
    data = pd.DataFrame(rows)
    if data.empty:
        raise SystemExit("no trade records available")

    # Import direction: the partner supplies the reporter.
    edges = data.rename(columns={
        "partner_iso3": "source",
        "reporter_iso3": "target",
        "partner_name": "source_name",
        "reporter_name": "target_name",
    })[["source", "target", "source_name", "target_name", "year",
        "cmd_code", "flow_code", "primary_value", "net_weight"]]
    edges = edges[(edges["source"] != "") & (edges["target"] != "")]
    edges = edges[edges["source"] != edges["target"]]
    edges = edges.sort_values(["source", "target", "year", "cmd_code"])
    edges.to_csv(os.path.join(args.out_dir, "trade_edges.tsv"),
                 sep="\t", index=False)

    # Aggregate network across commodities and years.
    aggregate = (edges.groupby(["source", "target"], as_index=False)
                 .agg(primary_value=("primary_value", "sum"),
                      net_weight=("net_weight", "sum")))
    aggregate.to_csv(os.path.join(args.out_dir, "trade_edges_aggregate.tsv"),
                     sep="\t", index=False)

    # Node table with weighted in-degree (import exposure) and out-degree
    # (role as a supplier).
    nodes = pd.Index(pd.concat([edges["source"], edges["target"]]).unique())
    in_value = aggregate.groupby("target")["primary_value"].sum()
    out_value = aggregate.groupby("source")["primary_value"].sum()
    node_table = pd.DataFrame({"iso3": nodes})
    name_lookup = dict(zip(edges["source"], edges["source_name"]))
    name_lookup.update(dict(zip(edges["target"], edges["target_name"])))
    node_table["name"] = node_table["iso3"].map(name_lookup)
    node_table["import_value"] = node_table["iso3"].map(in_value).fillna(0)
    node_table["export_value"] = node_table["iso3"].map(out_value).fillna(0)
    node_table = node_table.sort_values("import_value", ascending=False)
    node_table.to_csv(os.path.join(args.out_dir, "trade_nodes.tsv"),
                      sep="\t", index=False)

    n_nodes = len(nodes)
    n_edges = len(aggregate)
    density = n_edges / (n_nodes * (n_nodes - 1)) if n_nodes > 1 else 0
    stats = {
        "nodes": n_nodes,
        "directed_edges": n_edges,
        "density": density,
        "edge_records": len(edges),
        "years": sorted(edges["year"].unique().tolist()),
        "commodities": sorted(edges["cmd_code"].unique().tolist()),
    }
    with open(os.path.join(args.out_dir, "network_stats.json"), "w",
              encoding="utf-8") as handle:
        json.dump(stats, handle, indent=2)

    print("network: %d nodes, %d directed edges, density %.4f" %
          (n_nodes, n_edges, density))
    print("top import exposure:")
    for _, row in node_table.head(5).iterrows():
        print("  %s %s" % (row["iso3"], row["import_value"]))


if __name__ == "__main__":
    main()
