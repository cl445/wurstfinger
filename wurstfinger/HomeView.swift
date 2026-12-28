//
//  HomeView.swift
//  wurstfinger
//
//  Created by Claas Flint on 26.10.25.
//

import SwiftUI

/// The keyboard itself, ready to type on before it is enabled in iOS, with the
/// next things to do below it.
struct HomeView: View {
    @StateObject private var languageSettings = LanguageSettings.shared

    @AppStorage(AppSettingsKey.onboardingKeyboardInstalled.rawValue, store: OnboardingProgress.store)
    private var keyboardInstalled = false

    @ReportedFullAccess private var fullAccessStatus

    @AppStorage(SettingsKey.keyAspectRatio.rawValue, store: SharedDefaults.store)
    private var keyAspectRatio = DeviceLayout.defaultKeyAspectRatio

    @AppStorage(SettingsKey.keyboardWidthPoints.rawValue, store: SharedDefaults.store)
    private var keyboardWidth = DeviceLayout.defaultKeyboardWidth

    @AppStorage(SettingsKey.keyboardHorizontalPosition.rawValue, store: SharedDefaults.store)
    private var keyboardHorizontalPosition = DeviceLayout.defaultKeyboardPosition

    @AppStorage(SettingsKey.selectedThemeLight.rawValue, store: SharedDefaults.store)
    private var selectedThemeLight: String?

    @AppStorage(SettingsKey.selectedThemeDark.rawValue, store: SharedDefaults.store)
    private var selectedThemeDark: String?

    @AppStorage(SettingsKey.hasSeparateDarkTheme.rawValue, store: SharedDefaults.store)
    private var hasSeparateDarkTheme = false

    /// Observed so the themes row follows a rename.
    @AppStorage(SettingsKey.userThemes.rawValue, store: SharedDefaults.store)
    private var userThemesData: Data?

    private var isSetupNeeded: Bool {
        OnboardingProgress.isSetupNeeded(isMarkedInstalled: keyboardInstalled, fullAccessStatus: fullAccessStatus)
    }

    var body: some View {
        NavigationStack {
            // No vertical padding: the form has to reach under the tab bar.
            PreviewSettingsLayout(spacing: 0, verticalPadding: 0) {
                InteractiveKeyboardPreview(
                    aspectRatio: $keyAspectRatio,
                    width: $keyboardWidth,
                    position: $keyboardHorizontalPosition,
                    title: "Try the keyboard"
                )
            } controls: {
                Form {
                    if isSetupNeeded {
                        setupSection
                    }
                    shortcutsSection
                }
                .contentMargins(.top, 16, for: .scrollContent)
            }
            .navigationTitle("Wurstfinger")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var setupSection: some View {
        Section {
            NavigationLink(destination: OnboardingContentView()) {
                Label("Set Up the Keyboard", systemImage: "list.number")
                    .fontWeight(.semibold)
            }
            .foregroundStyle(.white)
            // Gives the disclosure arrow its light variant on the accent color.
            .environment(\.colorScheme, .dark)
            .listRowBackground(Color.accentColor)
        }
    }

    private var shortcutsSection: some View {
        Section {
            NavigationLink(destination: GestureGuideView()) {
                SettingsRow(icon: "hand.draw", color: .purple, title: "Learn the Gestures")
            }

            NavigationLink(destination: LanguageSelectionView()) {
                SettingsRow(
                    icon: "globe", color: .blue,
                    title: "Languages",
                    subtitle: SettingsView.enabledLanguagesSummary(for: languageSettings)
                )
            }

            NavigationLink(destination: StyleSettingsView()) {
                SettingsRow(
                    icon: "paintbrush", color: .cyan,
                    title: "Themes",
                    subtitle: SettingsView.selectedThemesDescription(
                        lightId: selectedThemeLight,
                        darkId: selectedThemeDark,
                        hasSeparateDarkTheme: hasSeparateDarkTheme,
                        userThemes: ThemeStore.userThemes(from: userThemesData)
                    )
                )
            }
        }
    }
}

#Preview {
    HomeView()
}
