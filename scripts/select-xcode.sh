#!/bin/bash
#
# select-xcode.sh
# Select the newest installed release of one Xcode major version on a CI runner.
#
# The image default can lag behind the SDK that App Store Connect requires, so
# the workflows choose explicitly and fail if that major version is missing.
# Betas are skipped, also when a plain name such as Xcode_27.4.app links to
# one: App Store Connect rejects builds made with them.
#
# Usage: ./scripts/select-xcode.sh <major>
#   XCODE_SEARCH_DIR  where to look (default: /Applications)
#   DRY_RUN=1         print the choice without switching to it

set -euo pipefail

MAJOR="${1:?Usage: select-xcode.sh <major>}"
SEARCH_DIR="${XCODE_SEARCH_DIR:-/Applications}"

XCODE_APP=$(
    for app in "$SEARCH_DIR/Xcode_$MAJOR".*app; do
        [ -e "$app" ] || continue
        real=$(cd "$app" && pwd -P)
        case "$(basename "$real" | tr '[:upper:]' '[:lower:]')" in
            (*beta*) continue ;;
        esac
        echo "$real"
    done | sort -uV | tail -n 1
)

if [ -z "$XCODE_APP" ]; then
    echo "::error::No Xcode $MAJOR release found in $SEARCH_DIR"
    ls -d "$SEARCH_DIR"/Xcode*.app || true
    exit 1
fi

echo "Selecting $XCODE_APP"
if [ "${DRY_RUN:-}" = "1" ]; then
    exit 0
fi
sudo xcode-select -s "$XCODE_APP/Contents/Developer"
xcodebuild -version
