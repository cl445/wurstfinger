# Contributing

Bug reports, ideas and pull requests are welcome. For anything larger than a small fix, please [open an issue](https://github.com/cl445/wurstfinger/issues) first, so we can agree on the behavior before you put work into it.

## Building

You need a Mac with Xcode 26 or newer. The code uses the iOS 26 SDK for Liquid Glass; the app itself runs on iOS 17 and later.

```bash
git clone https://github.com/cl445/wurstfinger.git
cd wurstfinger
xed wurstfinger.xcodeproj
```

Run the `Wurstfinger` scheme on a simulator. The app shows how to add the keyboard under **Settings › General › Keyboard › Keyboards**.

To build from the command line:

```bash
xcodebuild build -scheme Wurstfinger -destination 'platform=iOS Simulator,name=iPhone 17'
```

If you don't have an iPhone 17 simulator, use the name of one listed by `xcrun simctl list devices available`.

To run it on your own iPhone, choose your development team and your own bundle identifiers for the app and the keyboard extension. Both also need your own app group in place of `group.de.akator.wurstfinger.shared`, in the entitlements and in `SharedDefaults.swift`. Please keep these changes out of your pull request.

## Running the Tests

```bash
xcodebuild test -scheme Wurstfinger -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:WurstfingerTests
```

These are the unit tests CI runs. The UI tests are in the `WurstfingerUITests` target and do not run in CI, so run them yourself when you change something they cover.

The UI tests that only take screenshots skip themselves unless `TEST_RUNNER_GENERATE_SCREENSHOTS=1` is set in the environment of `xcodebuild`. `scripts/generate-screenshots.sh` takes the screenshots for the README this way, and `scripts/generate-appstore-screenshots.sh` those for the App Store. [`scripts/README.md`](scripts/README.md) has the details.

## Linting

Install the tools and the pre-commit hook:

```bash
brew install swiftformat swiftlint markdownlint-cli2
./scripts/install-hooks.sh
```

The hook formats staged Swift files, fixes what it can in staged Markdown, checks names against the glossary, and stops the commit if something is left. CI runs the same checks on every pull request.

To run the Markdown and naming checks by hand:

```bash
markdownlint-cli2 "**/*.md"
python3 scripts/check_naming.py check
```

The naming check needs Python 3.11 or newer.

## Naming

[`docs/GLOSSARY.md`](docs/GLOSSARY.md) defines the words the code uses for modes, slots, gestures and the pipeline. Check it before you name a type or function. The part a script can check is in [`glossary.toml`](glossary.toml).

## Project Layout

| Path | Contents |
| --- | --- |
| `wurstfinger/` | The app: settings, setup guide, theme editor |
| `wurstfingerKeyboard/Definition/` | Layouts, key bindings and compose rules, described as data |
| `wurstfingerKeyboard/Runtime/` | Gesture recognition, action pipeline, themes and views |
| `wurstfingerKeyboard/Settings/` | Settings shared by the app and the keyboard |
| `wurstfingerTests/` | Unit tests (Swift Testing) |
| `wurstfingerUITests/` | UI and screenshot tests |
| `docs/` | FAQ, glossary and localization notes |
| `scripts/` | Screenshots, naming check and git hooks |

To change a layout or add a language, work in `Definition/`. The runtime reads the layouts as data and rarely needs a change.

## Pull Requests

- Branch from `develop` and open the pull request against it.
- Add tests for changed behavior. With Swift Testing, name a test after what it asserts and leave out the `test` prefix.
- Add a line under **Unreleased** in [`CHANGELOG.md`](CHANGELOG.md) if users will notice the change.
- Translate new interface text into all app languages. [`docs/localization.md`](docs/localization.md) explains where the strings go.
- Write commit subjects in Title Case and the imperative, for example "Fix Gesture Detection Threshold".
- Add a screenshot or recording for visual changes.
