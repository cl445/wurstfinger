//
//  AppStoreScreenshotView.swift
//  wurstfinger
//
//  Screenshot view for App Store showing keyboard with sample text
//

import SwiftUI

struct AppStoreScreenshotView: View {
    @StateObject private var viewModel = KeyboardViewModel(shouldPersistSettings: false)
    @State private var colorScheme: ColorScheme?

    // Sample text to display - can be overridden via environment
    @State private var displayText: String = "I love it!"
    @State private var receivedText: String = "How do you like the new keyboard?"
    @State private var headline: String = ""
    @State private var inputText: String = ""
    @State private var trail: ScreenshotTrail?
    @State private var scene = AppStoreScreenshotScene.chat
    @State private var languageId = "en_US"

    /// Explicit theme injection for screenshots: FORCE_THEME names a theme id
    /// ("classic", "liquid-glass", "dark-gold"). Defaults to the default theme so
    /// leftover simulator state can never recolor screenshot output.
    private let forcedTheme: KeyboardThemeDefinition = ProcessInfo.processInfo
        .environment["FORCE_THEME"]
        .flatMap { BuiltInThemes.theme(id: $0) } ?? BuiltInThemes.defaultTheme

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                headlineArea
                    .padding(.top, proxy.safeAreaInsets.top)

                if scene == .chat {
                    chatScene(size: proxy.size, bottomInset: proxy.safeAreaInsets.bottom)
                } else {
                    AppStoreScreenshotGallery(scene: scene, languageId: languageId)
                        .padding(.bottom, max(proxy.safeAreaInsets.bottom, 20) + 8)
                }
            }
            .ignoresSafeArea()
        }
        .background(Self.canvasColor.ignoresSafeArea())
        .preferredColorScheme(colorScheme)
        .statusBarHidden(true)
        .onAppear {
            configureFromEnvironment()
        }
    }

    /// The dark key color of the Gold theme, so the frame matches the keyboard.
    private static let canvasColor = Color(red: 0.16, green: 0.19, blue: 0.25)

    private func chatScene(size: CGSize, bottomInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            chatArea
            textInputBar
            keyboard(width: size.width)
                .padding(.top, 10)
                .padding(.bottom, max(bottomInset, 20))
                .background(Color.keyboardBackdropStandIn)
        }
        .background(Color(.systemBackground))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36))
    }

    private var headlineArea: some View {
        Text(headline)
            .font(.system(size: 38, weight: .bold, design: .rounded))
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            // Two lines high, so the scene starts at the same height below a
            // headline of one line.
            .frame(maxWidth: .infinity, minHeight: 92, maxHeight: 92)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 28)
    }

    /// The keyboard at the bottom of the mock chat. Its geometry is fully
    /// forced onto the non-persisting view model, so the standard render path
    /// applies. The forced theme keeps screenshots deterministic (see
    /// `forcedTheme`).
    private func keyboard(width: CGFloat) -> some View {
        let metrics = KeyboardLayoutMetrics.resolve(
            wishWidth: width * Self.keyboardWidthFraction,
            aspectRatio: 1,
            columns: viewModel.currentArrangement?.columns ?? 4,
            availableWidth: width,
            screenHeight: 0
        )
        return DataDrivenKeyboardRootView(viewModel: viewModel, overrideWidth: width, themeOverride: forcedTheme)
            .frame(width: width, height: metrics.totalHeight)
            .overlay(alignment: .topLeading) {
                if let trail {
                    GestureTrailShape(
                        points: trail.points(in: metrics, containerWidth: width),
                        headWidth: GestureTrailOverlay.headWidth(for: metrics)
                    )
                    .fill(forcedTheme.resolved().gestureTrail.opacity(0.7))
                }
            }
            .onAppear { viewModel.keyboardWidth = metrics.keyboardWidth }
            // `.contain` promotes the per-key accessibilityIdentifiers into
            // a queryable container so UI tests can find keys by slot id.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("screenshotKeyboard")
    }

    private static let keyboardWidthFraction: CGFloat = 0.94

    private var chatArea: some View {
        VStack(spacing: 0) {
            // App header bar (simulated)
            HStack {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.accentColor)

                Spacer()

                VStack(spacing: 2) {
                    Text("Sarah")
                        .font(.headline)
                        .fontWeight(.semibold)
                    Text("online")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Image(systemName: "video")
                    .font(.system(size: 18))
                    .foregroundColor(.accentColor)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Divider()

            // Chat-style message display
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Received message
                    HStack(alignment: .bottom, spacing: 8) {
                        receivedMessageBubble(receivedText)
                        Spacer(minLength: 50)
                    }

                    // Sent message (our text)
                    HStack(alignment: .bottom, spacing: 8) {
                        Spacer(minLength: 50)
                        sentMessageBubble(displayText)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
        }
    }

    private var textInputBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "camera.fill")
                .font(.system(size: 20))
                .foregroundColor(.secondary)

            // Text field simulation
            HStack {
                if inputText.isEmpty {
                    Text(languageId.hasPrefix("de") ? "Nachricht" : "Message")
                        .foregroundColor(Color(.placeholderText))
                } else {
                    HStack(spacing: 1) {
                        // The letter the drawn gesture types stands out.
                        Text(inputText.dropLast()) + Text(inputText.suffix(1))
                            .fontWeight(.bold)
                            .foregroundColor(forcedTheme.resolved().gestureTrail.opacity(1))
                        Rectangle().fill(Color.accentColor).frame(width: 2, height: 22)
                    }
                    .font(.system(size: 20))
                }

                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(.secondarySystemBackground))
            .cornerRadius(18)

            Image(systemName: "arrow.up.circle.fill")
                .font(.system(size: 28))
                .foregroundColor(.accentColor)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private func receivedMessageBubble(_ text: String) -> some View {
        Text(text)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemBackground))
            .foregroundColor(.primary)
            .cornerRadius(18)
    }

    private func sentMessageBubble(_ text: String) -> some View {
        Text(text)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.accentColor)
            .foregroundColor(.white)
            .cornerRadius(18)
    }

    private func configureFromEnvironment() {
        let env = ProcessInfo.processInfo.environment

        // Load the forced language (default: English for App Store screenshots)
        // on the view model only — the screenshot view must never persist into
        // the real shared app-group store (`shouldPersistSettings: false`).
        languageId = env["FORCE_LANGUAGE"] ?? languageId
        viewModel.loadDefinition(for: languageId)
        scene = env["FORCE_SCENE"].flatMap(AppStoreScreenshotScene.init) ?? scene

        // Square cells. Forcing all layout inputs on the non-persisting view
        // model means shouldPersistSettings: false fully controls rendering —
        // nothing is read from (or written to) the user's real settings store.
        // The width is set in `keyboard(width:)`.
        viewModel.keyAspectRatio = 1.0
        viewModel.keySpacing = DeviceLayout.defaultKeySpacing
        viewModel.keyboardHorizontalPosition = 0.5

        // Set keyboard mode
        if let forcedMode = env["FORCE_LAYER"] {
            switch forcedMode {
            case "numbers":
                viewModel.switchToMode(ModeNames.numeric)
            case "symbols":
                viewModel.switchToMode(ModeNames.symbols)
            case "upper":
                viewModel.switchToMode(ModeNames.shifted)
            case "lower":
                viewModel.switchToMode(ModeNames.main)
            default:
                break
            }
        }

        // Set appearance
        if let forcedAppearance = env["FORCE_APPEARANCE"] {
            switch forcedAppearance {
            case "dark":
                colorScheme = .dark
            case "light":
                colorScheme = .light
            default:
                colorScheme = nil
            }
        }

        // Set display text (sent message)
        if let forcedText = env["FORCE_TEXT"] {
            displayText = forcedText
        }

        headline = env["FORCE_HEADLINE"] ?? ""
        inputText = env["FORCE_INPUT_TEXT"] ?? ""
        trail = env["FORCE_TRAIL"].flatMap(ScreenshotTrail.init)

        // Set received message text
        if let forcedReceived = env["FORCE_RECEIVED_TEXT"] {
            receivedText = forcedReceived
        }
    }
}

/// A gesture drawn onto the keyboard as the gesture trail would show it.
private enum ScreenshotTrail: String {
    /// Swipe up on the center key.
    case swipe
    /// Circle on the bottom right letter key.
    case circle

    func points(in metrics: KeyboardLayoutMetrics, containerWidth: CGFloat) -> [CGPoint] {
        func center(column: Int, row: Int) -> CGPoint {
            CGPoint(
                x: (containerWidth - metrics.keyboardWidth) / 2 + KeyboardConstants.Layout.horizontalPadding
                    + CGFloat(column) * (metrics.cellWidth + KeyboardConstants.Layout.gridHorizontalSpacing)
                    + metrics.cellWidth / 2,
                y: KeyboardConstants.Layout.verticalPaddingTop
                    + CGFloat(row) * (metrics.cellHeight + KeyboardConstants.Layout.gridVerticalSpacing)
                    + metrics.cellHeight / 2
            )
        }
        switch self {
        case .swipe:
            let start = center(column: 1, row: 1)
            return (0 ... 12).map { step in
                let progress = CGFloat(step) / 12
                return CGPoint(
                    x: start.x + sin(progress * .pi) * metrics.cellWidth * 0.04,
                    y: start.y - progress * metrics.cellHeight * 0.85
                )
            }
        case .circle:
            let middle = center(column: 2, row: 2)
            let radius = metrics.cellWidth * 0.36
            return (0 ... 32).map { step in
                let angle = -CGFloat.pi / 2 + CGFloat(step) / 32 * 2 * .pi * 0.93
                return CGPoint(x: middle.x + cos(angle) * radius, y: middle.y + sin(angle) * radius)
            }
        }
    }
}

#Preview("Light - Letters") {
    AppStoreScreenshotView()
        .preferredColorScheme(.light)
}

#Preview("Dark - Letters") {
    AppStoreScreenshotView()
        .preferredColorScheme(.dark)
}
