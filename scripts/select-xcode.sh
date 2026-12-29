#!/bin/bash
#
# select-xcode.sh
# Select the newest usable release of one Xcode major version on a CI runner.
#
# The image default can lag behind the SDK that App Store Connect requires, so
# the workflows choose explicitly and fail if no version fits. Skipped are:
# - Betas, also when a plain name such as Xcode_27.4.app links to one: App
#   Store Connect rejects builds made with them.
# - Versions whose iOS simulator runtime is not installed: the runner images
#   can carry an Xcode without it, and xcodebuild may then find no simulator.
#
# Usage: ./scripts/select-xcode.sh <major>
#   XCODE_SEARCH_DIR  where to look (default: /Applications)
#   DRY_RUN=1         print the choice without switching to it

set -euo pipefail

MAJOR="${1:?Usage: select-xcode.sh <major>}"
SEARCH_DIR="${XCODE_SEARCH_DIR:-/Applications}"

# Installed releases, newest first, each once however many links point to it.
CANDIDATES=$(
    for app in "$SEARCH_DIR/Xcode_$MAJOR".*app; do
        [ -e "$app" ] || continue
        real=$(cd "$app" && pwd -P)
        case "$(basename "$real" | tr '[:upper:]' '[:lower:]')" in
            (*beta*) continue ;;
        esac
        echo "$real"
    done | sort -urV
)

# One "major.minor" per line; runtimes can carry a patch version, SDKs do not.
RUNTIMES=$(xcrun simctl list runtimes available | sed -nE 's/^iOS ([0-9]+\.[0-9]+).*/\1/p')

XCODE_APP=""
while IFS= read -r app; do
    [ -n "$app" ] || continue
    sdk=$(DEVELOPER_DIR="$app/Contents/Developer" xcrun --sdk iphonesimulator --show-sdk-version)
    if grep -qxF "$sdk" <<< "$RUNTIMES"; then
        XCODE_APP="$app"
        break
    fi
    echo "Skipping $app: no iOS $sdk simulator runtime"
done <<< "$CANDIDATES"

if [ -z "$XCODE_APP" ]; then
    echo "::error::No Xcode $MAJOR release with its iOS simulator runtime found in $SEARCH_DIR"
    ls -d "$SEARCH_DIR"/Xcode*.app || true
    exit 1
fi

echo "Selecting $XCODE_APP"
if [ "${DRY_RUN:-}" = "1" ]; then
    exit 0
fi
sudo xcode-select -s "$XCODE_APP/Contents/Developer"
xcodebuild -version
