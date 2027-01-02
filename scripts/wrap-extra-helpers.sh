#!/bin/zsh
# Xcode build phase: wraps the embedded ThawExtraHelper executable into one
# .app per Apple menu extra, for the Space indicator and for each of
# the user's own items, then removes the bare copy. Each bundle needs its own identifier,
# because macOS 27 conceals status items per bundle.
set -euo pipefail
extras="${TARGET_BUILD_DIR}/${CONTENTS_FOLDER_PATH}/Library/Extras"
exe="$extras/ThawExtraHelper"
[[ -f $exe ]] || { echo "warning: wrap-extra-helpers: $exe not found"; exit 0; }
identity="${EXPANDED_CODE_SIGN_IDENTITY:--}"
for role in focus timemachine timer airdrop nowplaying user textinput space wifi bluetooth sound custom1 custom2 custom3 custom4; do
    "${SRCROOT}/scripts/assemble-extra-helper.sh" "$exe" "$extras" "${PRODUCT_BUNDLE_IDENTIFIER}" "$role" "$identity"
done
rm -f "$exe"
