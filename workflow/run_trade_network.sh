#!/bin/bash
# End-to-end construction of the animal-source food trade network.
# Set COMTRADE_API_KEY for the authenticated endpoint; otherwise the public
# preview endpoint is used. MAX_COMBINATIONS optionally limits a small test.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

RAW_DIR="$PROJECT_ROOT/data/raw/trade"
REF_DIR="$RAW_DIR/reference"
RESULTS_DIR="$PROJECT_ROOT/results/trade"
mkdir -p "$RAW_DIR" "$REF_DIR" "$RESULTS_DIR"

fetch_args=(
    --config "$PROJECT_ROOT/config/trade.conf"
    --raw-out "$RAW_DIR/trade_flows.jsonl"
    --reference-dir "$REF_DIR"
)
if [ -n "${MAX_COMBINATIONS:-}" ]; then
    fetch_args+=(--max-combinations "$MAX_COMBINATIONS")
fi

python "$PROJECT_ROOT/bin/trade/fetch_trade_flows.py" "${fetch_args[@]}"
python "$PROJECT_ROOT/bin/trade/build_trade_network.py" \
    --raw-in "$RAW_DIR/trade_flows.jsonl" --out-dir "$RESULTS_DIR"

echo TRADE_NETWORK_DONE
