# Wurstfinger

[![App Store](https://img.shields.io/badge/App%20Store-Download-black?logo=apple&logoColor=white)](https://apps.apple.com/de/app/wurstfinger/id6754844184)
[![TestFlight](https://img.shields.io/badge/TestFlight-Join%20Beta-blue?logo=apple&logoColor=white)](https://testflight.apple.com/join/trX4rBPf)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

*The keyboard for fat fingers.*

Wurstfinger is an iOS keyboard with a few large keys instead of many small ones. Nine letter keys sit in a 3×3 grid; you tap them for the most common letters and swipe on them for everything else. The layout is inspired by MessagEase, and the compose rules come from Thumb-Key.

*Wurstfinger* is German for "sausage finger", the kind that always hits the key next to the one you wanted.

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/keyboard-lower-light.webp" alt="Letters in the Gold theme, Light Mode" width="100%">
      <p align="center"><i>Letters, Light Mode</i></p>
    </td>
    <td width="50%">
      <img src="docs/images/keyboard-lower-dark.webp" alt="Letters in the Gold theme, Dark Mode" width="100%">
      <p align="center"><i>Letters, Dark Mode</i></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/keyboard-numbers-light.webp" alt="Numbers in the Gold theme, Light Mode" width="100%">
      <p align="center"><i>Numbers, Light Mode</i></p>
    </td>
    <td width="50%">
      <img src="docs/images/keyboard-numbers-dark.webp" alt="Numbers in the Gold theme, Dark Mode" width="100%">
      <p align="center"><i>Numbers, Dark Mode</i></p>
    </td>
  </tr>
</table>

The screenshots show the English layout in the Gold theme.

## Download

Get Wurstfinger from the [App Store](https://apps.apple.com/de/app/wurstfinger/id6754844184). It needs iOS 17 or later.

To try changes before they are released, join the [TestFlight beta](https://testflight.apple.com/join/trX4rBPf). It gets nightly builds from the `develop` branch.

The app walks you through adding the keyboard in the iOS settings and has a test area for practicing.

## How Typing Works

The examples use the English layout shown above.

| Gesture | What it does | Example |
| --- | --- | --- |
| Tap | Types the large letter in the middle of the key | Tap `o` → `o` |
| Swipe | Types the small character in that direction | Swipe up on `o` → `u` |
| Return swipe: out and back without lifting | Types the capital of a small letter, or an alternate symbol | `u` → `U`, `?` → `¿` |
| Circle on a key | Types the capital letter | Circle on `o` → `O` |
| Accent after a letter | Combines the two | `a`, then `´` → `á` |
| Drag on the space bar | Moves the cursor | |
| Drag on the delete key | Deletes as you drag: before the cursor, or after it if you drag right | |
| Hold the delete key | Keeps deleting until you lift the finger | |

Expect to be slow at first. It takes practice before your thumbs know where the letters are.

## Features

- **26 keyboard layouts**: Arabic, Croatian, English, Estonian-Finnish, Finnish, French, German, Greek, Hebrew, Hindi, Italian, Japanese (Hiragana), Japanese (Katakana), Korean, Persian, Polish, Portuguese, Russian, Spanish, Spanish-Catalan, Swedish, Tagalog, Thai, Ukrainian, Urdu, and Vietnamese (with Telex input)
- **Themes**: Gold, Classic and Liquid Glass are included. Duplicate one to change its colors, borders, corners and gesture trail, with separate colors for Light and Dark Mode if you like
- **Long press**: holding a letter key can type a number or the capital letter, or do nothing
- **Size and shape**: set the keyboard's width and position, the shape of the keys and the gap between them
- **Typing aids**: optional auto-capitalization, a period on double space, and haptic feedback you can adjust or turn off
- **App in 23 languages**: [a few screens](docs/localization.md) are English only

## Privacy

Wurstfinger does not connect to the internet and does not collect what you type.

"Allow Full Access" is optional. Typing, moving the cursor and deleting work without it. The keyboard needs it for haptic feedback, for copy, cut and paste, and for sharing changes made on the keyboard, such as switching the language, with the app. The [privacy policy](PRIVACY.md) has the details.

## Help and Feedback

The [FAQ](docs/FAQ.md) covers the bar below the keyboard, Vietnamese Telex and why a keyboard cannot select text. For bugs and ideas, [open an issue](https://github.com/cl445/wurstfinger/issues). The [changelog](CHANGELOG.md) lists what changed in each version.

## Contributing

Pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to build the app, run the tests and prepare a change.

## License

[MIT](LICENSE)

## Acknowledgements

- [MessagEase](https://www.exideas.com/ME/) for the original layout concepts
- [Thumb-Key](https://github.com/dessalines/thumb-key) for inspiration and compose rules
