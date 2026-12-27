#!/usr/bin/env bash
# Builds the Widgets module alone and runs it as /Applications/Thaw Widgets Debug.app
# (org.thaw.dev.module.widgets), with its own settings. Thaw and Thaw Debug are left as they are.
#
# Usage:
#   ./scripts/devrun-widgets.sh           # build, install and open with its window
#   ./scripts/devrun-widgets.sh --quit    # quit it and remove the app
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Thaw Widgets Debug"
DEST="/Applications/$APP_NAME.app"
PROCESS_PATTERN="^${DEST//./\\.}/Contents/MacOS/ThawWidgets( |$)"

quit_running_app() {
    pkill -f "$PROCESS_PATTERN" 2>/dev/null || return 0
    for _ in {1..10}; do
        pgrep -f "$PROCESS_PATTERN" >/dev/null || return 0
        sleep 0.3
    done
    echo "error: $APP_NAME is still running; quit it first." >&2
    return 1
}

case "${1:-}" in
    "") ;;
    --quit)
        quit_running_app
        rm -rf "$DEST"
        echo "Removed $DEST"
        exit 0
        ;;
    *)
        echo "Unknown option: $1 (--quit or nothing)" >&2
        exit 2
        ;;
esac

swift build --package-path packages/ThawWidgets -c release --product ThawWidgets
BIN=$(swift build --package-path packages/ThawWidgets -c release --show-bin-path)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
./scripts/assemble-module.sh "$BIN/ThawWidgets" "$WORK" org.thaw.dev widgets "$APP_NAME" 1.0 >/dev/null
APP="$WORK/$APP_NAME.app"

# A module inside Thaw uses the libraries in Thaw's Frameworks folder. Alone it brings its own.
FRAMEWORKS="$APP/Contents/Frameworks"
mkdir -p "$FRAMEWORKS"
copy_libraries() {
    local library
    otool -L "$1" | sed -n 's#^[[:space:]]*@rpath/\(lib[^ ]*\.dylib\).*#\1#p' | while read -r library; do
        [[ -f "$BIN/$library" && ! -f "$FRAMEWORKS/$library" ]] || continue
        cp "$BIN/$library" "$FRAMEWORKS/"
        copy_libraries "$BIN/$library"
    done
}
copy_libraries "$BIN/ThawWidgets"
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/ThawWidgets" 2>/dev/null
# Without the hardened runtime, which refuses libraries that have no team.
codesign --force --deep --sign - "$APP" 2>/dev/null

quit_running_app
rm -rf "$DEST"
ditto "$APP" "$DEST"
ARGUMENT=$(sed -n 's/.*showWindowArgument = "\(.*\)".*/\1/p' packages/ThawModuleKit/Sources/ThawModuleKit/*.swift | head -1)
open "$DEST" --args "$ARGUMENT"
# Long enough for a launch that fails to have ended.
sleep 3
PID=$(pgrep -f "$PROCESS_PATTERN") || {
    echo "error: $APP_NAME did not stay open; check Console for a crash report." >&2
    exit 1
}
echo "Running $APP_NAME (PID $PID)."
