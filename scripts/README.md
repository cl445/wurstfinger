# Scripts

Developer tooling: screenshot generation, the naming checker, and the git hooks
that run them.

## generate-screenshots.sh

Automatically generates screenshots of the keyboard for documentation purposes.

### Usage

```bash
cd wurstfinger
./scripts/generate-screenshots.sh
```

The `ScreenshotTests` skip themselves unless the test runner sees
`GENERATE_SCREENSHOTS=1`, so a plain `xcodebuild test` does not pay for ~15 app
relaunches. The script sets `TEST_RUNNER_GENERATE_SCREENSHOTS=1` in the
environment of `xcodebuild`; do the same when invoking it by hand. As an
argument it would not reach the test runner.

### What it does

1. Runs UI tests (`ScreenshotTests`) that capture the keyboard in different states
2. Uses English keyboard layout for consistency
3. Automatically crops screenshots to keyboard area only
4. Converts screenshots to WebP format for optimal file size
5. Exports screenshots to `docs/images/`
6. Screenshots are captured for:
   - Lower case layout (light & dark theme)
   - Numbers layer (light & dark theme)

### Requirements

- Xcode 16+
- An available iPhone simulator (the script picks the first non-SE iPhone it finds)
- `xcpretty` gem (install with `gem install xcpretty`)
- Python 3 with Pillow and NumPy (install with `pip3 install Pillow numpy`)

### Output

Screenshots are saved to `../docs/images/` as WebP files:

- `keyboard-lower-light.webp` - Lower case layout (light theme)
- `keyboard-lower-dark.webp` - Lower case layout (dark theme)
- `keyboard-numbers-light.webp` - Numbers layer (light theme)
- `keyboard-numbers-dark.webp` - Numbers layer (dark theme)

All screenshots are automatically cropped to show only the keyboard area.

## Screenshot Implementation Details

The screenshot system consists of:

1. **KeyboardShowcaseView.swift** - Special view that displays the keyboard with minimal spacing
2. **ScreenshotTests.swift** - UI tests that capture screenshots in different states
3. **wurstfingerApp.swift** - Launch argument support for screenshot mode
4. **generate-screenshots.sh** - Script that orchestrates everything and converts to WebP

The app enters "screenshot mode" when launched with the `SCREENSHOT_MODE` argument, which displays a minimal keyboard preview. Environment variables control the appearance:

- `FORCE_LANGUAGE` - Sets keyboard language (e.g., "en_US")
- `FORCE_LAYER` - Sets keyboard layer ("lower", "upper", "numbers", "symbols")
- `FORCE_APPEARANCE` - Sets the system appearance ("light", "dark")
- `FORCE_THEME` - Sets the keyboard theme by id ("classic", "liquid-glass", "dark-gold", "black-yellow")

## check_naming.py

Checks Swift identifiers against the domain vocabulary in `glossary.toml` and
reports every spelling that vocabulary rejects. Needs Python 3.11 or newer for
`tomllib`; no third-party packages.

```bash
python3 scripts/check_naming.py check            # what CI and the pre-commit hook run
python3 scripts/check_naming.py list <path>      # the findings in one file or directory
python3 scripts/check_naming.py list --statistics # a tally per rejected spelling
python3 scripts/check_naming.py update           # re-freeze the budget after a rename
python3 scripts/check_naming.py render           # regenerate docs/GLOSSARY.md sections 7-9
python3 scripts/check_naming.py sync-lint        # regenerate the glossary_* rules in .swiftlint.yml
```

A backlog, while there is one, lives in `.naming-budget.json`: one entry per
file, holding the number of rejected names it carries. A file may not exceed its
entry, and a file without one may not carry a single rejected name — so legacy
code is grandfathered while new code is not. `update` writes the current counts,
refuses to record a number that grew unless `--allow-raise` says why, and deletes
the file once the last entry reaches zero. That has happened: there is no budget
file today, and the check allows no rejected spelling anywhere.

`sync-lint` writes one SwiftLint custom rule per rejected spelling, so a
violation shows up in Xcode while typing rather than only in CI. A rule with a
backlog excludes the files carrying it — CI lints with `--strict`, and a warning
in legacy code would block every commit — while the budget keeps those same files
from growing. With the backlog empty, no rule carries exclusions.

The vocabulary itself, the zones, and the reasoning are in
[`docs/GLOSSARY.md`](../docs/GLOSSARY.md).
