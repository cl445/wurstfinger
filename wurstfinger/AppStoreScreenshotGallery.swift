//
//  AppStoreScreenshotGallery.swift
//  Wurstfinger
//
//  The App Store screenshots that show several keyboards at once.
//

import SwiftUI

/// What an App Store screenshot shows below its headline.
enum AppStoreScreenshotScene: String {
    /// One keyboard under a mock chat.
    case chat
    /// The built-in themes.
    case themes
    /// Layouts in different scripts.
    case languages
}

/// Keyboards stacked beside their names.
struct AppStoreScreenshotGallery: View {
    let scene: AppStoreScreenshotScene
    /// Layout of the keyboards that show off a theme.
    let languageId: String

    private struct Item: Identifiable {
        let id: String
        let name: String
        let languageId: String
        let theme: KeyboardThemeDefinition
    }

    private var items: [Item] {
        switch scene {
        case .chat:
            []
        case .themes:
            [BuiltInThemes.darkGold, BuiltInThemes.classic, BuiltInThemes.liquidGlass].map { theme in
                Item(id: theme.id, name: theme.displayName, languageId: languageId, theme: theme)
            }
        case .languages:
            [LanguageDefinitions.greek, LanguageDefinitions.hindi, LanguageDefinitions.korean].map { language in
                Item(
                    id: language.id,
                    // "Ελληνικά (Greek)": the name in its own script is enough.
                    name: language.title.components(separatedBy: " (")[0],
                    languageId: language.id,
                    theme: BuiltInThemes.defaultTheme
                )
            }
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 18
            let count = CGFloat(max(items.count, 1))
            let height = (proxy.size.height - spacing * (count - 1)) / count
            VStack(spacing: spacing) {
                ForEach(items) { item in
                    HStack(spacing: 16) {
                        Text(item.name)
                            .font(.system(size: 26, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        AppStoreScreenshotMiniKeyboard(languageId: item.languageId, theme: item.theme, height: height)
                    }
                }
            }
        }
        .padding(.horizontal, 24)
    }
}

/// A complete keyboard with square keys, sized to a given height.
private struct AppStoreScreenshotMiniKeyboard: View {
    let theme: KeyboardThemeDefinition
    let height: CGFloat
    @StateObject private var viewModel: KeyboardViewModel

    init(languageId: String, theme: KeyboardThemeDefinition, height: CGFloat) {
        self.theme = theme
        self.height = height
        _viewModel = StateObject(wrappedValue: {
            let viewModel = KeyboardViewModel(shouldPersistSettings: false)
            viewModel.loadDefinition(for: languageId)
            viewModel.keyAspectRatio = 1
            viewModel.keySpacing = DeviceLayout.defaultKeySpacing
            viewModel.keyboardHorizontalPosition = 0.5
            return viewModel
        }())
    }

    var body: some View {
        let rows = KeyboardConstants.KeyDimensions.totalRows
        let cellSize = (height - KeyboardLayoutMetrics.verticalChrome(rows: rows)) / CGFloat(rows)
        let width = KeyboardConstants.Calculations.squareKeyboardWidth(
            cellSize: cellSize,
            columns: viewModel.currentArrangement?.columns ?? 4
        )
        DataDrivenKeyboardRootView(viewModel: viewModel, overrideWidth: width, themeOverride: theme)
            .frame(width: width, height: height)
            .background(Color.keyboardBackdropStandIn)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .onAppear { viewModel.keyboardWidth = width }
    }
}
