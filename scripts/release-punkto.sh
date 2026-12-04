#!/usr/bin/env bash
# Runs release-punkto.yml on a punkto-* tag picked from the remote's, so a typo can't reach it.
# Steps before tagging: docs/RELEASES.md, "Punkto".
set -euo pipefail

REPO="${REPO:-thaw-app/Thaw}"
WORKFLOW="release-punkto.yml"

command -v gh >/dev/null || { echo "gh is required" >&2; exit 1; }

# Newest first, in the shape the workflow accepts.
tags=()
while IFS= read -r line; do
    tags+=("$line")
done < <(
    gh api --paginate "repos/$REPO/tags" --jq '.[].name' \
        | grep -E '^punkto-[0-9]+\.[0-9]+\.[0-9]+(-(alpha|nightly|beta|rc)\.[0-9]+)?$'
)
((${#tags[@]})) || { echo "no punkto-* tags on $REPO" >&2; exit 1; }

if command -v fzf >/dev/null; then
    tag="$(printf '%s\n' "${tags[@]}" | fzf --prompt='tag> ' --height=20)"
else
    PS3="tag> "
    select tag in "${tags[@]}"; do [[ -n "$tag" ]] && break; done
fi
[[ -n "${tag:-}" ]] || { echo "no tag selected" >&2; exit 1; }

ask() { # ask <prompt> <default-y|default-n>
    local reply suffix="[y/N]"
    [[ "$2" == y ]] && suffix="[Y/n]"
    read -r -p "$1 $suffix " reply
    reply="${reply:-$2}"
    [[ "$reply" =~ ^[Yy] ]]
}

dry_run=false; publish_release=false; publish_appcast=false

ask "Dry run (build and report, publish nothing)?" n && dry_run=true
if [[ "$dry_run" == false ]]; then
    ask "Publish the GitHub Release (otherwise it stays a draft)?" n && publish_release=true
    # The workflow pushes the appcast only once the release is published.
    if [[ "$publish_release" == true ]]; then
        publish_appcast=true
        ask "Push the signed appcast to thaw-app/punkto-updates?" y || publish_appcast=false
    fi
fi

cat <<SUMMARY

  repo       $REPO
  tag        $tag
  dry run    $dry_run
  publish    $publish_release
  appcast    $publish_appcast

SUMMARY
ask "Dispatch?" n || { echo "aborted"; exit 1; }

gh workflow run "$WORKFLOW" --repo "$REPO" --ref "$tag" \
    -f tag="$tag" \
    -f dry_run="$dry_run" \
    -f publish_release="$publish_release" \
    -f publish_appcast="$publish_appcast"

echo "dispatched; watch with: gh run list --repo $REPO --workflow $WORKFLOW"
