"""Fetch bilateral animal-source food trade flows from UN Comtrade.

Records are written immediately so an interrupted run can resume. In preview
mode each reporter, year and commodity is queried separately; in authenticated
mode reporters are batched into one call per year and commodity. Aggregate
partners such as the World total are removed because the network needs
country-to-country edges.
"""
import argparse
import json
import os
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from comtrade_client import (ComtradeClient, QuotaExceededError,  # noqa: E402
                             load_simple_conf)


# Real countries carry a standard three-letter ISO code. Aggregate partners
# such as the World total, free zones and unspecified regions use other codes.
COUNTRY_RE = re.compile(r"^[A-Z]{3}$")


def split_csv(value):
    return [part.strip() for part in value.split(",") if part.strip()]


def is_total_row(row):
    """Keep the aggregate row in authenticated data.

    Authenticated records split one trade flow across customs procedures,
    modes of transport and a second partner. The C00 total customs procedure
    with mode of transport zero and no second partner holds the country-level
    total and is reported by every country, so the other breakdowns are excluded
    to avoid double counting.
    """
    return (str(row.get("customsCode")) == "C00"
            and str(row.get("motCode")) == "0"
            and row.get("partner2Code") == 0)


def build_result(row, iso_map, name_map, flow):
    """Convert one Comtrade row, or return None for an aggregate partner."""
    reporter = int(row.get("reporterCode", -1))
    partner = int(row.get("partnerCode", -1))
    partner_iso = iso_map.get(partner, "")
    if not COUNTRY_RE.fullmatch(partner_iso or ""):
        return None
    return {
        "reporter_code": reporter,
        "partner_code": partner,
        "reporter_iso3": iso_map.get(reporter, ""),
        "partner_iso3": partner_iso,
        "reporter_name": name_map.get(reporter, ""),
        "partner_name": name_map.get(partner, ""),
        "year": int(row.get("period", 0)),
        "cmd_code": str(row.get("cmdCode", "")),
        "flow_code": flow,
        "primary_value": row.get("primaryValue"),
        "net_weight": row.get("netWeight"),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", required=True)
    parser.add_argument("--raw-out", required=True)
    parser.add_argument("--reference-dir", required=True)
    parser.add_argument("--max-combinations", type=int, default=0,
                        help="optional cap for a small preview test run")
    args = parser.parse_args()

    conf = load_simple_conf(args.config)
    # Reporters are kept as integers so resume keys match the stored records.
    reporters = [int(code) for code in split_csv(conf["TRADE_REPORTERS"])]
    years = [int(code) for code in split_csv(conf["TRADE_YEARS"])]
    cmd_codes = split_csv(conf["TRADE_CMD_CODES"])
    flow = conf["TRADE_FLOW"]

    client = ComtradeClient(conf["COMTRADE_API_BASE"], args.reference_dir)
    iso_map, name_map = client.country_maps()
    max_records = 100000 if client.authenticated else 500

    os.makedirs(os.path.dirname(args.raw_out), exist_ok=True)
    completed = set()
    seen_records = set()
    if os.path.exists(args.raw_out):
        with open(args.raw_out, encoding="utf-8") as handle:
            for line in handle:
                record = json.loads(line)
                completed.add((record["reporter_code"], record["year"],
                               record["cmd_code"]))
                seen_records.add((record["reporter_code"],
                                  record["partner_code"], record["year"],
                                  record["cmd_code"], record["flow_code"]))

    written = 0
    quota_hit = False
    try:
        with open(args.raw_out, "a", encoding="utf-8") as handle:
            if client.authenticated:
                # One batched call per year and commodity covers every reporter.
                for year in years:
                    for cmd in cmd_codes:
                        needed = [(r, int(year), cmd) for r in reporters]
                        if all(key in completed for key in needed):
                            continue
                        rows = client.query_batch(reporters, year, cmd, flow,
                                                  max_records)
                        for row in rows:
                            if not is_total_row(row):
                                continue
                            result = build_result(row, iso_map, name_map, flow)
                            if result is None:
                                continue
                            if result["reporter_iso3"] not in [
                                    iso_map.get(int(r), "") for r in reporters]:
                                continue
                            record_key = (result["reporter_code"],
                                          result["partner_code"],
                                          result["year"], result["cmd_code"],
                                          result["flow_code"])
                            if record_key in seen_records:
                                continue
                            seen_records.add(record_key)
                            handle.write(json.dumps(result) + "\n")
                            written += 1
                        time.sleep(0.2)
            else:
                combinations = [(r, y, c) for r in reporters for y in years
                                for c in cmd_codes]
                if args.max_combinations:
                    combinations = combinations[:args.max_combinations]
                for reporter, year, cmd in combinations:
                    if (reporter, int(year), cmd) in completed:
                        continue
                    rows = client.query(reporter, year, cmd, flow, max_records)
                    for row in rows:
                        result = build_result(row, iso_map, name_map, flow)
                        if result is None:
                            continue
                        record_key = (result["reporter_code"],
                                      result["partner_code"],
                                      result["year"], result["cmd_code"],
                                      result["flow_code"])
                        if record_key in seen_records:
                            continue
                        seen_records.add(record_key)
                        handle.write(json.dumps(result) + "\n")
                        written += 1
                    time.sleep(1.2)
    except QuotaExceededError:
        quota_hit = True

    mode = "authenticated" if client.authenticated else "preview"
    print("fetched %d new bilateral records; mode=%s" % (written, mode))
    if quota_hit:
        print("quota exhausted; completed records were kept. Re-run after the "
              "quota resets or provide COMTRADE_API_KEY to resume.")


if __name__ == "__main__":
    main()
