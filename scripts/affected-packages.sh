#!/bin/sh
# Reads changed paths, one per line, and prints the packages under packages/ they
# can break: a package whose sources changed and every package that depends on it,
# or only the package itself when just its Tests folder changed. A change to the
# package test scripts names every package.
#
#   git diff --name-only origin/development...HEAD | sh scripts/affected-packages.sh
set -u

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$ROOT" || exit 1

all=$(for dir in packages/*/; do basename "$dir"; done)
changed=""
alone=""
while IFS= read -r path; do
    case "$path" in
    scripts/test-packages.sh | scripts/affected-packages.sh)
        echo "$all"
        exit 0
        ;;
    packages/*/Tests/*)
        name=${path#packages/}
        alone="$alone ${name%%/*}"
        ;;
    packages/*/*)
        name=${path#packages/}
        changed="$changed ${name%%/*}"
        ;;
    esac
done

# Adds each package that names an affected one as a local dependency, until none is left.
affected=" $changed "
grew=true
while [ "$grew" = true ]; do
    grew=false
    for name in $all; do
        case "$affected" in *" $name "*) continue ;; esac
        dependencies=$(sed -n 's|.*path: *"\.\./\([A-Za-z0-9_]*\)".*|\1|p' "packages/$name/Package.swift" 2>/dev/null)
        for dependency in $dependencies; do
            case "$affected" in
            *" $dependency "*)
                affected="$affected$name "
                grew=true
                break
                ;;
            esac
        done
    done
done

for name in $all; do
    case " $affected $alone " in *" $name "*) echo "$name" ;; esac
done
