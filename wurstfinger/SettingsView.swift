//
//  SettingsView.swift
//  wurstfinger
//
//  Created by Claas Flint on 26.10.25.
//

import SwiftUI

struct SettingsView: View {
    @StateObject private var languageSettings = LanguageSettings.shared

    @AppStorage(SettingsKey.utilityColumnLeading.rawValue, store: SharedDefaults.store)
    private var utilityColumnLeading = false

    @AppStorage(SettingsKey.keyAspectRatio.rawValue, store: SharedDefaults.store)
    private var keyAspectRatio = DeviceLayout.defaultKeyAspectRatio

    @AppStorage(SettingsKey.keySpacing.rawValue, store: SharedDefaults.store)
    private var keySpacing = DeviceLayout.defaultKeySpacing

    @AppStorage(SettingsKey.keyboardWidthPoints.rawValue, store: SharedDefaults.store)
    private var keyboardWidth = DeviceLayout.defaultKeyboardWidth

    @AppStorage(SettingsKey.keyboardHorizontalPosition.rawValue, store: SharedDefaults.store)
    private var keyboardHorizontalPosition = DeviceLayout.defaultKeyboardPosition

    @AppStorage(SettingsKey.hapticIntensityTap.rawValue, store: SharedDefaults.store)
    private var hapticTapIntensity = Double(HapticSettings.defaultTapIntensity)

    @AppStorage(SettingsKey.hapticIntensityDrag.rawValue, store: SharedDefaults.store)
    private var hapticDragIntensity = Double(HapticSettings.defaultDragIntensity)

    @AppStorage(SettingsKey.numpadStyle.rawValue, store: SharedDefaults.store)
    private var numpadTypeRaw = NumpadType.phone.rawValue

    @AppStorage(SettingsKey.areWesternDigitsEnabled.rawValue, store: SharedDefaults.store)
    private var areWesternDigitsEnabled = false

    @AppStorage(SettingsKey.cursorMovementStyle.rawValue, store: SharedDefaults.store)
    private var cursorMovementTypeRaw = CursorMovementType.continuous.rawValue

    @AppStorage(SettingsKey.selectedThemeLight.rawValue, store: SharedDefaults.store)
    private var selectedThemeLight: String?

    @AppStorage(SettingsKey.selectedThemeDark.rawValue, store: SharedDefaults.store)
    private var selectedThemeDark: String?

    @AppStorage(SettingsKey.hasSeparateDarkTheme.rawValue, store: SharedDefaults.store)
    private var hasSeparateDarkTheme = false

    /// Observed so the themes row follows a rename, which leaves the selected
    /// ids untouched.
    @AppStorage(SettingsKey.userThemes.rawValue, store: SharedDefaults.store)
    private var userThemesData: Data?

    @AppStorage(SettingsKey.autoCapitalizeEnabled.rawValue, store: SharedDefaults.store)
    private var autoCapitalizeEnabled = false

    @AppStorage(SettingsKey.isLongPressDigitEnabled.rawValue, store: SharedDefaults.store)
    private var isLongPressDigitEnabled = false

    @AppStorage(SettingsKey.longPressType.rawValue, store: SharedDefaults.store)
    private var storedLongPressType: LongPressType?

    /// Shows the legacy on/off setting until the user makes an explicit choice.
    private var longPressType: Binding<LongPressType> {
        Binding(
            get: { .effective(stored: storedLongPressType, isLegacyDigitEnabled: isLongPressDigitEnabled) },
            set: { storedLongPressType = $0 }
        )
    }

    @AppStorage(SettingsKey.doubleSpacePeriodEnabled.rawValue, store: SharedDefaults.store)
    private var doubleSpacePeriodEnabled = false

    @AppStorage(SettingsKey.cutAllEnabled.rawValue, store: SharedDefaults.store)
    private var cutAllEnabled = false

    @AppStorage(SettingsKey.gestureTrailEnabled.rawValue, store: SharedDefaults.store)
    private var gestureTrailEnabled = false

    @ReportedFullAccess private var fullAccessStatus

    private let githubURL = URL(string: "https://github.com/cl445/wurstfinger")!
    private let issuesURL = URL(string: "https://github.com/cl445/wurstfinger/issues")!
    private let licenseURL = URL(string: "https://github.com/cl445/wurstfinger/blob/main/LICENSE")!

    @AppStorage(SettingsKey.expertModeEnabled.rawValue, store: SharedDefaults.store)
    private var expertModeEnabled = false

    @AppStorage(SettingsKey.areLetterLabelsHidden.rawValue, store: SharedDefaults.store)
    private var areLetterLabelsHidden = false

    @AppStorage(SettingsKey.areStandardSymbolLabelsHidden.rawValue, store: SharedDefaults.store)
    private var areStandardSymbolLabelsHidden = false

    @AppStorage(SettingsKey.areExtraSymbolLabelsHidden.rawValue, store: SharedDefaults.store)
    private var areExtraSymbolLabelsHidden = false

    var body: some View {
        NavigationStack {
            Form {
                generalSection
                gesturesSection
                appearanceSection
                feedbackSection
                expertSection
                aboutSection
            }
            .navigationTitle("Settings")
        }
    }

    // MARK: - Sections

    private var generalSection: some View {
        Section {
            NavigationLink(destination: LanguageSelectionView()) {
                SettingsRow(icon: "globe", color: .blue, title: "Languages", subtitle: Self.enabledLanguagesSummary(for: languageSettings))
            }

            Toggle(isOn: $utilityColumnLeading) {
                SettingsRow(
                    icon: "keyboard.badge.ellipsis", color: .indigo,
                    title: "Utility Keys on Left",
                    subtitle: String(localized: "Places globe, symbols, delete and return on the left")
                )
            }

            Toggle(isOn: $autoCapitalizeEnabled) {
                SettingsRow(
                    icon: "textformat.size.larger", color: .teal,
                    title: "Auto-Capitalize",
                    subtitle: String(localized: "Capitalize after sentence-ending punctuation")
                )
            }

            Toggle(isOn: $doubleSpacePeriodEnabled) {
                SettingsRow(
                    icon: "space", color: .mint,
                    title: "Double-Space Period",
                    subtitle: String(localized: "Type two spaces to insert a period")
                )
            }

            Picker(selection: longPressType) {
                Text("Off").tag(LongPressType.off)
                Text("Numbers").tag(LongPressType.digit)
                Text("Capital Letters").tag(LongPressType.uppercase)
            } label: {
                // No subtitle: next to the widest value ("Capital Letters")
                // it would push the picker onto a second line.
                SettingsRow(icon: "hand.tap", color: .pink, title: "Long Press")
            }

            Picker(selection: $cursorMovementTypeRaw) {
                Text("Continuous").tag(CursorMovementType.continuous.rawValue)
                Text("Step-by-step").tag(CursorMovementType.discrete.rawValue)
            } label: {
                SettingsRow(
                    icon: "cursor.rays", color: .green,
                    title: "Cursor Movement",
                    subtitle: cursorMovementTypeDescription
                )
            }
        } header: {
            Text("General")
        }
    }

    private var gesturesSection: some View {
        Section {
            Toggle(isOn: $gestureTrailEnabled) {
                SettingsRow(
                    icon: "scribble.variable", color: .purple,
                    title: "Gesture Trail",
                    subtitle: String(localized: "Draw the path your finger takes")
                )
            }

            Toggle(isOn: $cutAllEnabled) {
                SettingsRow(icon: "scissors", color: .red, title: "Cut All by Circling")
            }
        } header: {
            Text("Gestures")
        } footer: {
            // The explanation lives here rather than as a row subtitle: a
            // Toggle caps the height of its label, which clips the text in
            // languages whose title wraps. A footer is free to wrap.
            VStack(alignment: .leading, spacing: 6) {
                Text(cutAllDescription)
                if fullAccessStatus != .confirmed {
                    Text(
                        // swiftlint:disable:next line_length
                        "Cutting to the clipboard requires Full Access. Enable it in **Settings › Wurstfinger › Keyboards › Wurstfinger › Allow Full Access**."
                    )
                }
            }
        }
    }

    private var appearanceSection: some View {
        Section {
            NavigationLink(destination: StyleSettingsView()) {
                SettingsRow(icon: "paintbrush", color: .cyan, title: "Themes", subtitle: selectedThemesDescription)
            }

            NavigationLink(destination: LabelVisibilitySettingsView()) {
                SettingsRow(
                    icon: "eye.slash", color: .indigo,
                    title: "Label Visibility",
                    subtitle: labelVisibilityDescription
                )
            }

            NavigationLink(destination: AspectRatioSettingsView(aspectRatio: $keyAspectRatio)) {
                SettingsRow(
                    icon: "square.resize", color: .orange,
                    title: "Key Aspect Ratio",
                    subtitle: Self.keyAspectRatioSubtitle(for: keyAspectRatio)
                )
            }

            NavigationLink(destination: KeySpacingSettingsView()) {
                SettingsRow(
                    icon: "square.grid.3x3", color: .teal,
                    title: "Key Spacing",
                    subtitle: KeySpacingSettingsView.label(for: effectiveKeySpacing)
                )
            }

            NavigationLink(destination: KeyboardSizePositionSettingsView(width: $keyboardWidth, position: $keyboardHorizontalPosition)) {
                SettingsRow(
                    icon: "arrow.up.left.and.arrow.down.right",
                    color: .green,
                    title: "Size & Position",
                    subtitle: sizePositionDescription
                )
            }

            Picker(selection: $numpadTypeRaw) {
                Text("Phone (1-2-3)").tag(NumpadType.phone.rawValue)
                Text("Classic (7-8-9)").tag(NumpadType.classic.rawValue)
            } label: {
                SettingsRow(icon: "number.square", color: .purple, title: "Numpad Style", subtitle: numpadTypeDescription)
            }

            if languageSettings.hasLanguageWithNativeDigits {
                Toggle(isOn: $areWesternDigitsEnabled) {
                    SettingsRow(
                        icon: "1.square", color: .brown,
                        title: "Western Digits",
                        subtitle: String(localized: "Type 123 instead of native digits")
                    )
                }
            }
        } header: {
            Text("Appearance")
        } footer: {
            Text("Customize the look and feel of your keyboard.")
        }
    }

    private var feedbackSection: some View {
        Section {
            NavigationLink(destination: HapticSettingsView()) {
                SettingsRow(icon: "hand.tap", color: .red, title: "Haptic Feedback", subtitle: hapticModeDescription())
            }
        } header: {
            Text("Feedback")
        }
    }

    private var expertSection: some View {
        Section {
            NavigationLink(destination: ExpertSettingsView()) {
                SettingsRow(
                    icon: "slider.horizontal.3",
                    color: .orange,
                    title: "Expert",
                    subtitle: expertModeEnabled
                        ? String(localized: "Gesture tuning enabled")
                        : String(localized: "Advanced gesture settings")
                )
            }
        } header: {
            Text("Advanced")
        }
    }

    private var aboutSection: some View {
        Section {
            NavigationLink(destination: OnboardingContentView()) {
                Label {
                    Text("Setup")
                } icon: {
                    Image(systemName: "list.number")
                        .foregroundColor(.gray)
                }
            }

            HStack {
                Label {
                    Text("Version")
                } icon: {
                    Image(systemName: "info.circle")
                        .foregroundColor(.gray)
                }
                Spacer()
                Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
                    .foregroundColor(.secondary)
            }

            Link(destination: licenseURL) {
                HStack {
                    Label {
                        Text("License")
                    } icon: {
                        Image(systemName: "doc.text")
                            .foregroundColor(.gray)
                    }
                    Spacer()
                    Text("MIT")
                        .foregroundColor(.secondary)
                    Image(systemName: "arrow.up.forward")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            externalLink("GitHub", icon: "chevron.left.forwardslash.chevron.right", destination: githubURL)
            externalLink("Issues", icon: "exclamationmark.bubble", destination: issuesURL)

            NavigationLink(destination: ImprintView()) {
                Label {
                    Text("Imprint")
                } icon: {
                    Image(systemName: "building.2")
                        .foregroundColor(.gray)
                }
            }
        } header: {
            Text("About")
        }
    }

    private func externalLink(_ title: LocalizedStringKey, icon: String, destination: URL) -> some View {
        Link(destination: destination) {
            HStack {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: icon)
                        .foregroundColor(.gray)
                }
                Spacer()
                Image(systemName: "arrow.up.forward")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Helpers

    static func enabledLanguagesSummary(for languageSettings: LanguageSettings) -> String {
        let names = languageSettings.enabledLanguages.map(\.title)
        let list = if names.count <= 2 {
            names.joined(separator: ", ")
        } else {
            String(localized: "\(names[0]) + \(names.count - 1) more")
        }
        if let pinned = languageSettings.pinnedLanguage {
            return String(localized: "\(list) (default: \(pinned.title))")
        }
        return list
    }

    /// The key aspect ratio subtitle, e.g. `Current: 1.00:1`.
    ///
    /// The ratio is substituted with `String(format:)` instead of the localized
    /// string interpolation used everywhere else, on purpose: Foundation wraps
    /// every interpolated argument in a bidi isolate (U+2068 … U+2069) as soon as
    /// the resolved localization is right-to-left. That isolate covered only the
    /// number, so the `:1` that lives at the end of the translated template fell
    /// back to the Arabic/Hebrew paragraph direction and reordered — the subtitle
    /// read `1:1.00`. Substituted plainly, the digits, the decimal point and the
    /// colon form a single uninterrupted number run (UAX#9 rule W4 folds a lone
    /// common separator between two numbers into the number type), which stays
    /// left-to-right in every script.
    ///
    /// This is why the translated values must keep `:1` directly behind `%@`: a
    /// space in between splits the run and the reordering returns.
    /// `AspectRatioSubtitleTests` pins both halves of that contract.
    ///
    /// - Parameter bundle: Where the template is resolved from; `nil` is the
    ///   main bundle. Only the tests pass one. Foundation inserts the isolate
    ///   solely when the *resolved* localization is right-to-left, so under the
    ///   English test localization this body and the interpolating one it
    ///   replaced return byte-identical strings — resolving against the app's
    ///   `ar.lproj` is the only way a test can fail on a revert.
    static func keyAspectRatioSubtitle(for ratio: Double, bundle: Bundle? = nil) -> String {
        String(format: String(localized: "Current: %@:1", bundle: bundle), String(format: "%.2f", ratio))
    }

    /// The gap the keyboard draws, which a small keyboard limits.
    private var effectiveKeySpacing: Double {
        min(keySpacing, Double(SettingsLayoutMetrics.maxKeySpacing(width: keyboardWidth, aspectRatio: keyAspectRatio)))
    }

    private var sizePositionDescription: String {
        // Percent relative to the device-class default width (the wish is
        // stored in points; 100 % == DeviceLayout.defaultKeyboardWidth).
        let percent = Int((keyboardWidth / DeviceLayout.defaultKeyboardWidth * 100).rounded())
        let scale = "\(percent)%"
        return String(localized: "Scale: \(scale), Position: \(positionLabel(for: keyboardHorizontalPosition))")
    }

    private var selectedThemesDescription: String {
        Self.selectedThemesDescription(
            lightId: selectedThemeLight,
            darkId: selectedThemeDark,
            hasSeparateDarkTheme: hasSeparateDarkTheme,
            userThemes: ThemeStore.userThemes(from: userThemesData)
        )
    }

    /// The selected theme's name, or both names when light and dark differ.
    static func selectedThemesDescription(
        lightId: String?,
        darkId: String?,
        hasSeparateDarkTheme: Bool,
        userThemes: [KeyboardThemeDefinition]
    ) -> String {
        let names = [ColorScheme.light, .dark].map { appearance in
            ThemeStore.theme(
                lightId: lightId,
                darkId: darkId,
                hasSeparateDarkTheme: hasSeparateDarkTheme,
                for: appearance,
                lookup: { id in (BuiltInThemes.all + userThemes).first { $0.id == id } }
            ).displayName
        }
        return names[0] == names[1] ? names[0] : names.joined(separator: " · ")
    }

    private var labelVisibilityDescription: String {
        let hidden = [
            areLetterLabelsHidden ? String(localized: "letters") : nil,
            areStandardSymbolLabelsHidden ? String(localized: "standard symbols") : nil,
            areExtraSymbolLabelsHidden ? String(localized: "extra symbols") : nil,
        ].compactMap(\.self)
        if hidden.isEmpty {
            return String(localized: "All labels visible")
        }
        return String(localized: "Hiding \(hidden.joined(separator: ", "))")
    }

    private var cursorMovementTypeDescription: String {
        let cursorMovementType = CursorMovementType(rawValue: cursorMovementTypeRaw) ?? .continuous
        switch cursorMovementType {
        case .continuous:
            return String(localized: "Drag to move cursor")
        case .discrete:
            return String(localized: "Swipe per character, return-swipe per word")
        }
    }

    private var cutAllDescription: String {
        // The key keeps its clipboard gestures in both modes, so the text names
        // it by the label it carries in the letter mode, where the gesture is
        // found, and then says it survives the switch. Naming the numeric-mode
        // label instead is not possible: it is per language (abc, абв, かな).
        String(localized: """
        Circle the 123 key to cut the text around the cursor. \
        Swipe down on the same key to paste it back. \
        Both gestures stay on the key after it switches the keyboard to numbers.
        """)
    }

    private var numpadTypeDescription: String {
        let numpadType = NumpadType(rawValue: numpadTypeRaw) ?? .phone
        switch numpadType {
        case .phone:
            return String(localized: "Phone layout (1-2-3)")
        case .classic:
            return String(localized: "Classic layout (7-8-9)")
        }
    }

    private func positionLabel(for value: Double) -> String {
        if value < 0.25 {
            String(localized: "Left")
        } else if value > 0.75 {
            String(localized: "Right")
        } else {
            String(localized: "Center")
        }
    }

    private func hapticModeDescription() -> String {
        let tap: String = HapticIntensityLevel(storedIntensity: hapticTapIntensity).displayName
        let drag: String = HapticIntensityLevel(storedIntensity: hapticDragIntensity).displayName
        return String(localized: "Tap: \(tap) • Drag: \(drag)")
    }
}

struct SettingsRow: View {
    let icon: String
    let color: Color
    let title: LocalizedStringKey
    let subtitle: String?

    init(icon: String, color: Color, title: LocalizedStringKey, subtitle: String? = nil) {
        self.icon = icon
        self.color = color
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(.white)
                .frame(width: 32, height: 32)
                .background(color)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundColor(.primary)

                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

#Preview {
    SettingsView()
}
