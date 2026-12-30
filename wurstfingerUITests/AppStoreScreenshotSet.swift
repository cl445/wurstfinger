//
//  AppStoreScreenshotSet.swift
//  wurstfingerUITests
//
//  Texts and scenes of the App Store screenshots, per locale.
//

/// One App Store screenshot, as AppStoreScreenshotView reads it from the
/// launch environment.
struct AppStoreScreenshotConfiguration {
    let headline: String
    var received = ""
    var sent = ""
    /// Text in the input field. Its last letter is highlighted, so it has to be
    /// the one that `trail` types.
    var input = ""
    /// Gesture drawn on the keyboard: "swipe" or "circle".
    var trail = ""
    /// "chat", "themes" or "languages".
    var scene = "chat"
    var mode = "lower"
    var appearance = "light"

    var launchEnvironment: [String: String] {
        [
            "FORCE_HEADLINE": headline,
            "FORCE_RECEIVED_TEXT": received,
            "FORCE_TEXT": sent,
            "FORCE_INPUT_TEXT": input,
            "FORCE_TRAIL": trail,
            "FORCE_SCENE": scene,
            "FORCE_LAYER": mode,
            "FORCE_APPEARANCE": appearance
        ]
    }
}

struct AppStoreScreenshotSet {
    /// Folder below `fastlane/screenshots`.
    let locale: String
    /// Language the app itself runs in, for the theme names.
    let appLanguage: String
    /// Id of the keyboard layout.
    let layout: String
    let screenshots: [AppStoreScreenshotConfiguration]

    static let all = [german, english]

    private static let german = AppStoreScreenshotSet(locale: "de-DE", appLanguage: "de", layout: "de_DE", screenshots: [
        .init(
            headline: "Große Tasten für\ngroße Daumen",
            received: "Hast du eine neue Tastatur?",
            sent: "Ja, eine mit richtig großen Tasten"
        ),
        .init(
            headline: "Tippen\noder wischen",
            received: "Wo bleibst du?",
            sent: "Bin gleich da",
            input: "Und wo bist du",
            trail: "swipe"
        ),
        .init(
            headline: "Kreisen für\nGroßbuchstaben",
            received: "Kommt noch jemand mit?",
            sent: "Ja, Tom",
            input: "Und S",
            trail: "circle"
        ),
        .init(headline: "Dein Look", scene: "themes"),
        .init(
            headline: "Zahlen und\nSymbole",
            received: "Wann passt es dir?",
            sent: "Ich schau kurz nach",
            input: "19:30",
            mode: "numbers",
            appearance: "dark"
        ),
        .init(headline: "Layouts für\nviele Sprachen", scene: "languages")
    ])

    private static let english = AppStoreScreenshotSet(locale: "en-US", appLanguage: "en", layout: "en_US", screenshots: [
        .init(
            headline: "Large keys for\nbig thumbs",
            received: "Did you get a new keyboard?",
            sent: "Yes, one with really large keys"
        ),
        .init(
            headline: "Tap\nor swipe",
            received: "Where are you?",
            sent: "Almost there",
            input: "And where are you",
            trail: "swipe"
        ),
        .init(
            headline: "Circle for\ncapital letters",
            received: "Is anyone else coming?",
            sent: "Yes, Tom",
            input: "And S",
            trail: "circle"
        ),
        .init(headline: "Your look", scene: "themes"),
        .init(
            headline: "Numbers and\nsymbols",
            received: "What time works for you?",
            sent: "Let me check",
            input: "7:30",
            mode: "numbers",
            appearance: "dark"
        ),
        .init(headline: "Layouts for\nmany languages", scene: "languages")
    ])
}
