#!/bin/bash
# Fails unless the given git ref is the release tag for the project's version.
# Usage: check-release-tag.sh refs/tags/vX.Y.Z

set -euo pipefail

REF="${1:?usage: check-release-tag.sh <git ref>}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$REPO_ROOT/wurstfinger.xcodeproj/project.pbxproj"

VERSIONS=$(sed -n 's/^[[:space:]]*MARKETING_VERSION = \(.*\);$/\1/p' "$PROJECT" | sort -u)

if [ -z "$VERSIONS" ] || [ "$(echo "$VERSIONS" | wc -l)" -ne 1 ]; then
    echo "error: MARKETING_VERSION must be the same in every target, found: $(echo "$VERSIONS" | tr '\n' ' ')" >&2
    exit 1
fi

if [ "$REF" != "refs/tags/v$VERSIONS" ]; then
    echo "error: expected refs/tags/v$VERSIONS (MARKETING_VERSION), got $REF" >&2
    echo "Start the workflow for the tag: gh workflow run appstore-release.yml --ref v$VERSIONS" >&2
    exit 1
fi

echo "$REF matches MARKETING_VERSION $VERSIONS"
