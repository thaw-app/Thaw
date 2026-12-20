#!/usr/bin/env bash
# Runs the installed Thaw Debug through its latency benchmark on the live menu bar and prints how long the
# Thaw Bar, search, the icon pane and the hidden section took to reach the screen, in milliseconds. The agent rows are
# MenuBarAgent's time and have no budget. Exits 1 when a row misses its budget or the run did not finish.
# The rows and budgets are in Thaw/App/LatencyBench.swift.
#
# Usage:
#   ./scripts/bench-latency.sh
set -euo pipefail

# shellcheck source=scripts/bench-common.sh
source "$(dirname "$0")/bench-common.sh"
# A run takes about two minutes; a first scan that never settles gives up after two.
TIMEOUT_SECONDS=360

echo "Running $APP_NAME's latency benchmark on the live menu bar. This takes about two minutes."
bench_launch --bench-latency "$TIMEOUT_SECONDS"

printf '%-14s %8s %8s %8s %7s %12s  %s\n' "Row" "First" "Median" "Worst" "Missed" "Budget" "Result"
awk '
    $1 == "LATENCY" && $3 == "first" { printf "%-14s %8s %8s %8s %7s %12s  %s\n", $2, $4, $6, $8, $10, $12 "/" $13, $14 }
' "$BENCH_LOG"

bench_verdict LATENCY "$TIMEOUT_SECONDS"
