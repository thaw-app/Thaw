#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT
mkdir -p "$TEMP_DIR/scripts"
cp "$ROOT/scripts/affected-packages.sh" "$TEMP_DIR/scripts/"

package() {
    local name=$1
    shift
    mkdir -p "$TEMP_DIR/packages/$name"
    {
        echo 'let package = Package('
        for dependency in "$@"; do echo "    .package(path: \"../$dependency\"),"; done
        echo ')'
    } > "$TEMP_DIR/packages/$name/Package.swift"
}

package Base
package Middle Base
package App Middle
package Other

mkdir -p "$TEMP_DIR/Thaw" "$TEMP_DIR/packages/App/Sources"
touch "$TEMP_DIR/Thaw/Engine.swift" "$TEMP_DIR/Thaw/Store.swift"
ln -s ../../../Thaw/Engine.swift "$TEMP_DIR/packages/App/Sources/Engine.swift"
ln -s ../../../Thaw/Store.swift "$TEMP_DIR/packages/App/Sources/Store.swift"
# Its target's folder is gone, as after a change that deletes it.
ln -s ../../../Thaw/Gone/Gone.swift "$TEMP_DIR/packages/App/Sources/Gone.swift"
git -C "$TEMP_DIR" init -q
git -C "$TEMP_DIR" add -A

expect() {
    local expected=$1 actual
    actual=$(printf '%s\n' "${@:2}" | sh "$TEMP_DIR/scripts/affected-packages.sh" | tr '\n' ' ')
    if [[ "$actual" != "$expected" ]]; then
        printf 'For %s: expected "%s", got "%s"\n' "${*:2}" "$expected" "$actual" >&2
        exit 1
    fi
}

expect "App Base Middle " packages/Base/Sources/Base/A.swift
expect "Base " packages/Base/Tests/BaseTests/ATests.swift
expect "App " packages/App/Package.swift
expect "App Middle Other " packages/Middle/Sources/M.swift packages/Other/Tests/T.swift
expect "" Thaw/App/AppDelegate.swift .github/workflows/ci.yml
expect "App Base Middle Other " scripts/test-packages.sh
expect "App " Thaw/Engine.swift Thaw/Store.swift
expect "App " Thaw/Gone/Gone.swift

linked=$(sh "$TEMP_DIR/scripts/affected-packages.sh" --linked | tr '\n' ' ')
if [[ "$linked" != "Thaw/Engine.swift Thaw/Gone/Gone.swift Thaw/Store.swift " ]]; then
    printf 'For --linked: expected the three linked paths, got "%s"\n' "$linked" >&2
    exit 1
fi
echo "affected-packages tests passed."
