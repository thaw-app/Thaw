#!/usr/bin/env bash
# Runs the installed Thaw Debug through its resident memory benchmark on the live menu bar and prints
# the footprint at each stage. Exits 1 when a stage is over its budget or the run did not finish.
# The stages and budgets are in Thaw/App/ResidentBench.swift.
#
# Usage:
#   ./scripts/bench-resident.sh
set -euo pipefail

# shellcheck source=scripts/bench-common.sh
source "$(dirname "$0")/bench-common.sh"
# A run takes about three minutes; a first scan that never settles gives up after two.
TIMEOUT_SECONDS=420

echo "Running $APP_NAME's resident memory benchmark on the live menu bar. This takes about three minutes."
bench_launch --bench-resident "$TIMEOUT_SECONDS"

printf '%-16s %10s %8s  %s\n' "Stage" "MiB" "Budget" "Result"
awk '
    $1 == "RESIDENT" && $4 == "MiB" { printf "%-16s %10s %8s  %s\n", $2, $3, $6, ($3 > $6 ? "over" : "ok") }
    $1 == "RESIDENT" && $3 == "unreadable" { printf "%-16s %10s %8s  %s\n", $2, "?", $5, "unreadable" }
' "$BENCH_LOG"

bench_verdict RESIDENT "$TIMEOUT_SECONDS"
