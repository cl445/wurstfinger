#!/bin/bash
#
# generate-appstore-screenshots.sh
# Generate App Store screenshots in the flat per-locale layout that deliver
# uploads: fastlane/screenshots/<locale>/<size>_<NN>.png. deliver infers the
# device class from the pixel dimensions, so there must be NO subdirectories
# below the locale folder (nested APP_IPHONE_* folders are silently ignored).
#
# Rendered natively per device — no sips scaling, the display classes have
# slightly different aspect ratios:
# - 69: iPhone 17 Pro Max (1320 x 2868, 6.9")
# - 61: iPhone 16e       (1170 x 2532, 6.1")
#
# One test run captures every locale. Texts, scenes and locales are defined in
# wurstfingerUITests/AppStoreScreenshotSet.swift; the attachment names carry the
# locale and the number: appstore-<locale>-<NN>.
#
# Usage: ./scripts/generate-appstore-screenshots.sh

set -euo pipefail

# Change to project root
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/simulator-capture.sh
source "$SCRIPT_DIR/lib/simulator-capture.sh"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

echo -e "${BLUE}📱 Wurstfinger App Store Screenshot Generator${NC}"
echo ""

# Configuration
SCHEME="Wurstfinger"
TEST_TARGET="WurstfingerUITests/ScreenshotTests/testGenerateAppStoreKeyboardScreenshots"
SCREENSHOTS_ROOT="$PROJECT_ROOT/fastlane/screenshots"
LOCALES=("de-DE" "en-US")
SCREENSHOTS_PER_LOCALE=6
DERIVED_DATA="/tmp/WurstfingerAppStoreScreenshots"
TEMP_SCREENSHOTS="/tmp/wurstfinger-screenshots-raw"
# The set is collected here and replaces the committed one only when complete,
# so a failed run leaves the files that deliver uploads untouched.
STAGING_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/wurstfinger-appstore-set.XXXXXX")"

# size-prefix|simulator device name
TARGETS=(
    "69|iPhone 17 Pro Max"
    "61|iPhone 16e"
)

echo -e "${BLUE}📋 Configuration:${NC}"
echo "  Output: $SCREENSHOTS_ROOT/<locale>/<size>_<NN>.png"
for target in "${TARGETS[@]}"; do
    echo "  - ${target%%|*}: ${target#*|}"
done
echo ""

# Ensure cleanup runs on any exit (normal, error, or signal)
CURRENT_UDID=""
cleanup() {
    echo ""
    echo -e "${BLUE}🧹 Cleaning up...${NC}"
    if [ -n "$CURRENT_UDID" ]; then
        sim_status_bar_clear "$CURRENT_UDID"
        xcrun simctl shutdown "$CURRENT_UDID" 2>/dev/null || true
    fi
    rm -rf "$DERIVED_DATA"
    rm -rf "$TEMP_SCREENSHOTS"
    rm -rf "$STAGING_ROOT"
}
trap cleanup EXIT

for locale in "${LOCALES[@]}"; do
    mkdir -p "$STAGING_ROOT/$locale"
done

for target in "${TARGETS[@]}"; do
    SIZE_PREFIX="${target%%|*}"
    DEVICE_NAME="${target#*|}"

    echo -e "${BLUE}🔄 Capturing $SIZE_PREFIX screenshots on $DEVICE_NAME${NC}"

    UDID=$(sim_udid_for_name "$DEVICE_NAME")
    if [ -z "$UDID" ]; then
        echo -e "${RED}❌ Device not found: $DEVICE_NAME${NC}"
        echo "Available devices:"
        xcrun simctl list devices available | grep iPhone
        exit 1
    fi
    CURRENT_UDID="$UDID"
    echo "  UDID: $UDID"

    # Boot simulator
    echo "  Booting simulator..."
    sim_boot_and_wait "$UDID"

    # Override status bar to get consistent screenshots (Apple's standard 9:41)
    echo "  Setting consistent status bar..."
    sim_status_bar_941 "$UDID"

    # Run screenshot tests
    echo "  Running screenshot tests..."
    TEST_RESULT=0
    run_screenshot_tests \
        "$SCHEME" \
        "platform=iOS Simulator,id=$UDID" \
        "$TEST_TARGET" \
        "$DERIVED_DATA" || TEST_RESULT=$?

    if [ "$TEST_RESULT" -ne 0 ]; then
        # These screenshots ship to the App Store (deliver uploads with
        # overwrite_screenshots: true), so a partial set from a failed run
        # must never be used silently.
        echo -e "${RED}❌ Screenshot tests failed on $DEVICE_NAME (exit code: $TEST_RESULT)${NC}"
        echo -e "${RED}   Refusing to continue — a partial screenshot set must not ship.${NC}"
        exit 1
    fi

    # Find and extract screenshots from xcresult
    RESULTS_BUNDLE=$(find_xcresult_bundle "$DERIVED_DATA")
    if [ -z "$RESULTS_BUNDLE" ]; then
        echo -e "${RED}❌ No results bundle found${NC}"
        exit 1
    fi

    export_xcresult_attachments "$RESULTS_BUNDLE" "$TEMP_SCREENSHOTS"

    PNG_COUNT=$(find "$TEMP_SCREENSHOTS" -name "*.png" -type f | wc -l | tr -d ' ')
    echo "  Found $PNG_COUNT PNG files"
    if [ "$PNG_COUNT" -eq 0 ]; then
        echo -e "${RED}❌ No screenshots found for $DEVICE_NAME${NC}"
        exit 1
    fi

    # The exported files have UUID names; the manifest maps the attachment
    # names to them.
    NAMES_TO_FILES=$(manifest_names_to_files "$TEMP_SCREENSHOTS/manifest.json")
    for locale in "${LOCALES[@]}"; do
        while IFS=$'\t' read -r name exported; do
            [[ "$name" =~ ^appstore-$locale-([0-9][0-9]) ]] || continue
            filename="${SIZE_PREFIX}_${BASH_REMATCH[1]}.png"
            cp "$TEMP_SCREENSHOTS/$exported" "$STAGING_ROOT/$locale/$filename"
            echo "    ✓ $locale/$filename"
        done <<< "$NAMES_TO_FILES"
        COUNT=$(find "$STAGING_ROOT/$locale" -name "${SIZE_PREFIX}_*.png" -type f | wc -l | tr -d ' ')
        if [ "$COUNT" -ne "$SCREENSHOTS_PER_LOCALE" ]; then
            echo -e "${RED}❌ $locale has $COUNT screenshots on $DEVICE_NAME, expected $SCREENSHOTS_PER_LOCALE${NC}"
            exit 1
        fi
    done

    # Shut down before switching to the next device
    sim_status_bar_clear "$UDID"
    xcrun simctl shutdown "$UDID" 2>/dev/null || true
    CURRENT_UDID=""
    echo ""
done

for locale in "${LOCALES[@]}"; do
    mkdir -p "$SCREENSHOTS_ROOT/$locale"
    rm -f "$SCREENSHOTS_ROOT/$locale"/*.png
    cp "$STAGING_ROOT/$locale"/*.png "$SCREENSHOTS_ROOT/$locale/"
done

# Summary
echo ""
echo -e "${BLUE}📊 Summary:${NC}"
for locale in "${LOCALES[@]}"; do
    count=$(find "$SCREENSHOTS_ROOT/$locale" -maxdepth 1 -name "*.png" -type f | wc -l | tr -d ' ')
    echo "  $locale: $count screenshots"
done

echo ""
echo -e "${GREEN}✅ App Store screenshots generated successfully!${NC}"
echo ""
echo -e "${BLUE}📋 Next Steps:${NC}"
echo "  1. Review screenshots"
echo "  2. Commit and push"
echo "  3. Run fastlane release"
echo ""
echo -e "${GREEN}✨ Done!${NC}"
