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

    /// Explicit theme injection for screenshots: FORCE_THEME names a theme id
    /// ("classic", "liquid-glass", "dark-gold"). Defaults to the default theme so
    /// leftover simulator state can never recolor screenshot output.
    private let forcedTheme: KeyboardThemeDefinition = ProcessInfo.processInfo
        .environment["FORCE_THEME"]
        .flatMap { BuiltInThemes.theme(id: $0) } ?? BuiltInThemes.defaultTheme

    var body: some View {
        VStack(spacing: 0) {
            // iPhone status bar - at the very top
            statusBar

            // Chat area - takes remaining space
            chatArea

            // Text input bar directly above keyboard
            textInputBar

            // Keyboard at the bottom. Its geometry is fully forced onto the
            // non-persisting view model in configureFromEnvironment (square
            // cells at the full reference key height), so the standard render
            // path applies with no extra overrides here. The forced theme keeps
            // screenshots deterministic (see forcedTheme).
            DataDrivenKeyboardRootView(viewModel: viewModel, themeOverride: forcedTheme)
                .frame(maxWidth: .infinity)
                .background(Color.keyboardBackdropStandIn)
                // `.contain` promotes the per-key accessibilityIdentifiers into
                // a queryable container so UI tests can find keys by slot id.
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("screenshotKeyboard")
        }
        .ignoresSafeArea(edges: [.top, .bottom])
        .background(Color(.systemBackground))
        .preferredColorScheme(colorScheme)
        .statusBarHidden(true)
        .onAppear {
            configureFromEnvironment()
        }
    }

    private var statusBar: some View {
        HStack {
            Text("9:41")
                .font(.system(size: 15, weight: .semibold))

            Spacer()

            HStack(spacing: 5) {
                Image(systemName: "cellularbars")
                    .font(.system(size: 14))
                Image(systemName: "wifi")
                    .font(.system(size: 14))
                Image(systemName: "battery.100")
                    .font(.system(size: 18))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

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
                Text("Message")
                    .foregroundColor(Color(.placeholderText))
                    .font(.system(size: 16))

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
        viewModel.loadDefinition(for: env["FORCE_LANGUAGE"] ?? "en_US")

        // Square marketing cells (the marketing look): with point-anchored
        // metrics, aspect ratio 1.0 makes the cells square at any width; the
        // width below sizes them at exactly the full reference key height.
        // Forcing all layout inputs on the non-persisting view model means
        // shouldPersistSettings: false fully controls rendering — nothing is
        // read from (or written to) the user's real settings store.
        viewModel.keyAspectRatio = 1.0
        viewModel.keySpacing = DeviceLayout.defaultKeySpacing
        viewModel.keyboardHorizontalPosition = 0.5
        viewModel.keyboardWidth = KeyboardConstants.Calculations.squareKeyboardWidth(
            cellSize: KeyboardConstants.Calculations.screenshotCellSize,
            columns: viewModel.currentArrangement?.columns ?? 4
        )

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

        // Set received message text
        if let forcedReceived = env["FORCE_RECEIVED_TEXT"] {
            receivedText = forcedReceived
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
