#!/bin/sh
# Reads changed paths, one per line, and prints the packages under packages/ they
# can break: a package whose sources changed and every package that depends on it,
# or only the package itself when just its Tests folder changed. A change to the
# package test scripts names every package. A file a package compiles through a
# symlink counts as that package's; --linked prints those files.
#
#   git diff --name-only origin/development...HEAD | sh scripts/affected-packages.sh
set -u

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$ROOT" || exit 1

# Each tracked symlink under packages/, as its target's path, a tab and the package.
# The path comes from the link's text, so a target whose folder a change removed still counts.
links() {
    git ls-files -s -- packages | awk -F '\t' '$1 ~ /^120000 / { print $2 }' | while IFS= read -r link; do
        name=${link#packages/}
        printf '%s/%s\t%s\n' "$(dirname -- "$link")" "$(readlink "$link")" "${name%%/*}"
    done | awk -F '\t' '{
        n = split($1, parts, "/")
        depth = 0
        for (i = 1; i <= n; i++) {
            if (parts[i] == "" || parts[i] == ".") continue
            if (parts[i] == "..") { if (depth > 0) depth--; continue }
            kept[++depth] = parts[i]
        }
        path = kept[1]
        for (i = 2; i <= depth; i++) path = path "/" kept[i]
        print path "\t" $2
    }'
}

if [ "${1:-}" = "--linked" ]; then
    links | cut -f 1
    exit 0
fi

all=$(for dir in packages/*/; do basename "$dir"; done)
changed=""
alone=""
elsewhere=""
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
    *)
        elsewhere="$elsewhere$path
"
        ;;
    esac
done

if [ -n "$elsewhere" ]; then
    changed="$changed $(links | ELSEWHERE=$elsewhere awk -F '\t' '
        BEGIN { n = split(ENVIRON["ELSEWHERE"], list, "\n"); for (i = 1; i <= n; i++) seen[list[i]] = 1 }
        $1 in seen { printf " %s", $2 }')"
fi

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
