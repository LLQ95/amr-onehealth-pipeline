"""Link animal-source food trade intensity to genomic similarity.

The script reads the pairwise Mash distance matrix and the isolate table,
aggregates distances between countries, and joins the result with the total
bilateral trade from the Comtrade network. A Mantel test and a matrix
regression assess whether stronger trade is associated with smaller genomic
distance. The analysis is an association test and does not establish that
trade caused the observed transmission.
"""
import argparse
import os

import numpy as np
import pandas as pd
from scipy import stats


# Country names reported in the isolate metadata use full names, so they are
# mapped to ISO3 codes before joining the trade network.
COUNTRY_ISO3 = {
    "USA": "USA", "China": "CHN", "United Kingdom": "GBR", "Germany": "DEU",
    "Japan": "JPN", "Switzerland": "CHE", "Thailand": "THA",
    "South Korea": "KOR", "Ecuador": "ECU", "Cuba": "CUB",
    "South Africa": "ZAF", "Lebanon": "LBN", "Hong Kong": "HKG",
    "Australia": "AUS", "Viet Nam": "VNM", "Panama": "PAN", "Canada": "CAN",
    "Denmark": "DNK", "Taiwan": "TWN", "Sweden": "SWE", "France": "FRA",
    "Uganda": "UGA", "Ireland": "IRL", "Egypt": "EGY", "Spain": "ESP",
    "Italy": "ITA", "Czech Republic": "CZE", "Russia": "RUS",
    "New Zealand": "NZL", "Netherlands": "NLD", "Brazil": "BRA",
    "Mexico": "MEX", "Argentina": "ARG", "Singapore": "SGP", "Poland": "POL",
    "India": "IND", "Belgium": "BEL", "Norway": "NOR", "Finland": "FIN",
    "Greece": "GRC", "Portugal": "PRT", "Austria": "AUT", "Turkey": "TUR",
}


def accession_from_path(path):
    return os.path.basename(path).replace(".fna", "")


def load_distance_matrix(path):
    matrix = pd.read_csv(path, sep="\t", index_col=0)
    matrix.index = [accession_from_path(p) for p in matrix.index]
    matrix.columns = [accession_from_path(p) for p in matrix.columns]
    return matrix


def mantel(matrix_a, matrix_b, permutations=999, seed=20261215):
    """Mantel correlation with a permutation test on the upper triangle."""
    upper = np.triu_indices_from(matrix_a, k=1)
    a = matrix_a.values[upper]
    b = matrix_b.values[upper]
    observed = stats.spearmanr(a, b).statistic
    rng = np.random.default_rng(seed)
    permuted = np.empty(permutations)
    size = matrix_a.shape[0]
    for i in range(permutations):
        order = rng.permutation(size)
        shuffled = matrix_a.values[np.ix_(order, order)]
        permuted[i] = stats.spearmanr(shuffled[upper], b).statistic
    p_value = (np.sum(permuted >= observed) + 1) / (permutations + 1)
    return observed, p_value


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--mash", required=True)
    parser.add_argument("--table", required=True)
    parser.add_argument("--trade-edges", required=True)
    parser.add_argument("--out-dir", required=True)
    parser.add_argument("--min-isolates", type=int, default=5)
    args = parser.parse_args()
    os.makedirs(args.out_dir, exist_ok=True)

    distances = load_distance_matrix(args.mash)
    table = pd.read_csv(args.table, sep="\t")
    table["iso3"] = table["country"].map(COUNTRY_ISO3)
    table = table[table["iso3"].notna()]
    table = table[table["accession"].isin(distances.index)]

    # Keep countries with enough isolates for a stable between-country mean.
    counts = table.groupby("iso3")["accession"].nunique()
    keep = counts[counts >= args.min_isolates].index
    table = table[table["iso3"].isin(keep)]
    country_isolates = table.groupby("iso3")["accession"].apply(list)
    countries = sorted(country_isolates.index)

    records = []
    for i, country_a in enumerate(countries):
        for country_b in countries[i + 1:]:
            block = distances.loc[country_isolates[country_a],
                                  country_isolates[country_b]].values
            records.append({
                "country_a": country_a,
                "country_b": country_b,
                "mean_mash": float(np.mean(block)),
                "n_isolate_pairs": int(block.size),
            })
    pair_table = pd.DataFrame(records)

    # Total bilateral trade sums both directed edges for each country pair.
    trade = pd.read_csv(args.trade_edges, sep="\t")
    trade = trade[trade["primary_value"].notna()]
    trade_rows = []
    for i, country_a in enumerate(countries):
        for country_b in countries[i + 1:]:
            mask = (((trade["source"] == country_a) & (trade["target"] == country_b))
                    | ((trade["source"] == country_b) & (trade["target"] == country_a)))
            trade_rows.append({
                "country_a": country_a,
                "country_b": country_b,
                "total_trade": float(trade.loc[mask, "primary_value"].sum()),
            })
    trade_pairs = pd.DataFrame(trade_rows)
    pair_table = pair_table.merge(trade_pairs,
                                  on=["country_a", "country_b"], how="left")
    pair_table["log_trade"] = np.log10(pair_table["total_trade"] + 1)
    pair_table.to_csv(os.path.join(args.out_dir, "country_pair_link.tsv"),
                      sep="\t", index=False)

    # A binary indicator separates the question of whether two countries trade
    # from the dose-response question within the pairs that do trade.
    pair_table["trade_indicator"] = (pair_table["total_trade"] > 0).astype(int)

    traded = pair_table[pair_table["trade_indicator"] == 1]
    not_traded = pair_table[pair_table["trade_indicator"] == 0]
    group_test = stats.mannwhitneyu(traded["mean_mash"],
                                    not_traded["mean_mash"],
                                    alternative="two-sided")
    regression = stats.linregress(pair_table["log_trade"],
                                  pair_table["mean_mash"])
    within_trade = stats.spearmanr(traded["log_trade"],
                                   traded["mean_mash"])

    # Square matrices for Mantel tests over the retained countries.
    size = len(countries)
    genomic = np.full((size, size), np.nan)
    trade_matrix = np.zeros((size, size))
    indicator_matrix = np.zeros((size, size))
    index = {c: i for i, c in enumerate(countries)}
    for _, row in pair_table.iterrows():
        ia, ib = index[row["country_a"]], index[row["country_b"]]
        genomic[ia, ib] = genomic[ib, ia] = row["mean_mash"]
        trade_matrix[ia, ib] = trade_matrix[ib, ia] = row["log_trade"]
        indicator_matrix[ia, ib] = indicator_matrix[ib, ia] = row["trade_indicator"]
    np.fill_diagonal(genomic, 0)
    mantel_r, mantel_p = mantel(pd.DataFrame(genomic, index=countries,
                                             columns=countries),
                                pd.DataFrame(trade_matrix, index=countries,
                                             columns=countries))
    binary_mantel_r, binary_mantel_p = mantel(
        pd.DataFrame(genomic, index=countries, columns=countries),
        pd.DataFrame(indicator_matrix, index=countries, columns=countries))

    summary = pd.DataFrame([
        {"metric": "countries", "value": size},
        {"metric": "country_pairs", "value": len(pair_table)},
        {"metric": "pairs_with_trade", "value": len(traded)},
        {"metric": "mean_mash_traded", "value": traded["mean_mash"].mean()},
        {"metric": "mean_mash_not_traded",
         "value": not_traded["mean_mash"].mean()},
        {"metric": "group_mannwhitney_p", "value": group_test.pvalue},
        {"metric": "regression_slope", "value": regression.slope},
        {"metric": "regression_p", "value": regression.pvalue},
        {"metric": "regression_r2", "value": regression.rvalue ** 2},
        {"metric": "within_trade_spearman_r", "value": within_trade.statistic},
        {"metric": "within_trade_spearman_p", "value": within_trade.pvalue},
        {"metric": "mantel_r", "value": mantel_r},
        {"metric": "mantel_p", "value": mantel_p},
        {"metric": "binary_mantel_r", "value": binary_mantel_r},
        {"metric": "binary_mantel_p", "value": binary_mantel_p},
    ])
    summary.to_csv(os.path.join(args.out_dir, "trade_amr_summary.tsv"),
                   sep="\t", index=False)
    print(summary.to_string(index=False))


if __name__ == "__main__":
    main()
