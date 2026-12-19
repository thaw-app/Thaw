#!/usr/bin/env bash
# Shared by the benchmark scripts, which source it; it does nothing on its own. Sourcing it stops the
# script unless Thaw Debug is installed and not running. bench_launch then runs the app once with a
# benchmark argument on the live menu bar and leaves what it printed in $BENCH_LOG.
#
# Usage, from a script with set -euo pipefail:
#   source "$(dirname "$0")/bench-common.sh"
#   bench_launch --bench-name 300
#   bench_verdict NAME 300

APP_NAME="Thaw Debug"
APP="/Applications/$APP_NAME.app"
BUNDLE_ID="com.stonerl.Thaw.debug"
PROCESS_PATTERN="^${APP//./\\.}/Contents/MacOS/$APP_NAME( |$)"

if [[ ! -d "$APP" ]]; then
    echo "error: $APP is not installed. Build and install it with ./scripts/devrun.sh first." >&2
    exit 1
fi
# A benchmark measures a fresh launch, and a second copy would only hand over to the first.
if pgrep -f "$PROCESS_PATTERN" >/dev/null 2>&1; then
    echo "error: $APP_NAME is running. Quit it, then run this again." >&2
    exit 1
fi

BENCH_LOG=$(mktemp -t thaw-bench)
bench_watchdog=""
bench_cleanup() {
    [[ -n "$bench_watchdog" ]] && kill "$bench_watchdog" 2>/dev/null
    rm -f "$BENCH_LOG"
}
trap bench_cleanup EXIT

# bench_launch ARGUMENT TIMEOUT_SECONDS: runs the app with ARGUMENT and waits for it to quit.
bench_launch() {
    # Launched through LaunchServices so the app, not this terminal, holds its own permissions.
    open -W -n -a "$APP" --stdout "$BENCH_LOG" --args "$1" &
    local opener=$!
    # A hung run is asked to quit the normal way, so Thaw's own quit work still runs.
    (
        sleep "$2"
        osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1
    ) &
    bench_watchdog=$!
    wait "$opener" || true
}

# bench_verdict PREFIX TIMEOUT_SECONDS: prints the run's verdict, and fails unless it passed.
bench_verdict() {
    local verdict
    verdict=$(grep -E "^$1 (PASS|FAIL)" "$BENCH_LOG" | tail -n 1 || true)
    if [[ -z "$verdict" ]]; then
        echo "error: the benchmark did not finish within $2 seconds or $APP_NAME quit early." >&2
        tail -n 5 "$BENCH_LOG" >&2
        exit 1
    fi
    echo "${verdict#"$1" }"
    [[ "$verdict" == "$1 PASS" ]]
}
