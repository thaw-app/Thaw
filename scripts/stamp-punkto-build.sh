#!/bin/sh
# Xcode build phase: writes Thaw's version and commit into Punkto's Info.plist.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PLIST="${TARGET_BUILD_DIR}/${INFOPLIST_PATH}"
if [ ! -f "$PLIST" ]; then
    echo "warning: stamp-punkto-build: plist not found at $PLIST"
    exit 0
fi

if SHA=$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null); then
    if ! git -C "$ROOT" diff --quiet 2>/dev/null || ! git -C "$ROOT" diff --cached --quiet 2>/dev/null; then
        SHA="${SHA}-dirty"
    fi
else
    SHA="unknown"
fi

# The app target's: Thaw's other targets have versions of their own.
THAW_VERSION=$(awk -v app='PRODUCT_BUNDLE_IDENTIFIER = "com.stonerl.Thaw$(THAW_BUNDLE_ID_SUFFIX)";' '
    index($0, "buildSettings = {") { version = "" }
    $1 == "MARKETING_VERSION" { version = $3 }
    index($0, app) { gsub(/[";]/, "", version); print version; exit }
' "$ROOT/Thaw.xcodeproj/project.pbxproj")
THAW_VERSION=${THAW_VERSION:-unknown}

stamp() {
    /usr/libexec/PlistBuddy -c "Set :$1 $2" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Add :$1 string $2" "$PLIST"
}
stamp GitCommitSHA "$SHA"
stamp ThawVersion "$THAW_VERSION"
echo "stamp-punkto-build: Thaw $THAW_VERSION, commit $SHA"
