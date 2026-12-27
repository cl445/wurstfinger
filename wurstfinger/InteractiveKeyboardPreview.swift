//
//  InteractiveKeyboardPreview.swift
//  wurstfinger
//
//  Created by Claas Flint on 19.11.25.
//

import Combine
import SwiftUI

/// A simple in-memory text target that captures pipeline output
/// for the interactive preview.
private class PreviewTextTarget: TextInputTarget, ObservableObject {
    @Published var text: String = ""
    var documentContextBeforeInput: String? {
        text
    }

    var documentContextAfterInput: String? {
        nil
    }

    var selectedText: String? {
        nil
    }

    var hasFullAccess: Bool {
        false
    }

    func deleteBackward() {
        if !text.isEmpty {
            text.removeLast()
        }
    }

    func insertText(_ text: String) {
        self.text += text
    }

    func adjustTextPosition(byCharacterOffset _: Int) {}
}

struct InteractiveKeyboardPreview: View {
    @Binding var aspectRatio: Double
    /// Keyboard width wish in points (mirrors the persisted setting).
    @Binding var width: Double
    @Binding var position: Double

    /// Compact on an iPhone in landscape, where the preview gets the height
    /// that is left instead of claiming the keyboard's full height.
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// Forces the keyboard preview into a specific appearance (so the theme
    /// gallery can preview the light or dark slot regardless of the device
    /// setting). `nil` follows the system.
    var appearanceOverride: ColorScheme?

    /// Renders with an explicit theme instead of the stored selection, so the
    /// theme editor can preview unsaved edits through the real keyboard
    /// instead of a second, drift-prone mock renderer.
    var themeOverride: KeyboardThemeDefinition?

    /// Heading above the typed text.
    var title: LocalizedStringKey

    /// Shows the keyboard alone, without the heading and the typed text, and
    /// shrunk to at most this height. `nil` shows everything at full size.
    var compactHeight: CGFloat?

    /// Read here rather than passed in: every preview shows the stored spacing,
    /// and only its own settings page changes it.
    @AppStorage(SettingsKey.keySpacing.rawValue, store: SharedDefaults.store)
    private var keySpacing = DeviceLayout.defaultKeySpacing

    @StateObject private var previewViewModel = KeyboardViewModel(shouldPersistSettings: false)
    @StateObject private var previewTarget = PreviewTextTarget()
    @Environment(\.colorScheme) private var systemColorScheme

    init(
        aspectRatio: Binding<Double> = .constant(1.0),
        width: Binding<Double> = .constant(DeviceLayout.defaultKeyboardWidth),
        position: Binding<Double> = .constant(0.5),
        appearanceOverride: ColorScheme? = nil,
        themeOverride: KeyboardThemeDefinition? = nil,
        title: LocalizedStringKey = "Preview",
        compactHeight: CGFloat? = nil
    ) {
        _aspectRatio = aspectRatio
        _width = width
        _position = position
        self.appearanceOverride = appearanceOverride
        self.themeOverride = themeOverride
        self.title = title
        self.compactHeight = compactHeight
    }

    private var isCompact: Bool {
        verticalSizeClass == .compact
    }

    /// Factor that makes `content` fit into `available` without enlarging it.
    /// Bounded away from zero because an early layout pass can propose nothing.
    static func fitScale(for content: CGSize, in available: CGSize) -> CGFloat {
        guard content.width > 0, content.height > 0 else { return 1 }
        return min(1, max(0.1, min(available.width / content.width, available.height / content.height)))
    }

    /// Size the keyboard is laid out at before it is scaled down to the space
    /// there is. The compact layout uses the container width of portrait —
    /// which the keyboard keeps in landscape — so that its size and position
    /// show in the same proportions.
    private func contentSize(in available: CGSize) -> CGSize {
        guard isCompact else { return CGSize(width: available.width, height: previewHeight) }
        let screen = DeviceLayout.screenBounds
        let width = min(screen.width, screen.height) - 32
        return CGSize(
            width: width,
            height: previewViewModel.layoutMetrics(forContainerWidth: width).totalHeight
        )
    }

    private var previewHeight: CGFloat {
        // Same metrics the keyboard itself renders from, resolved against
        // the preview's container (the parents inset it 16 pt per side), so
        // the frame height always matches the rendered content height.
        let containerWidth = DeviceLayout.screenBounds.width - 32
        let metrics = previewViewModel.layoutMetrics(forContainerWidth: containerWidth)
        return KeyboardConstants.Preview.frameHeight(forContentHeight: metrics.totalHeight)
    }

    var body: some View {
        if let compactHeight {
            keyboard
                .frame(height: min(compactHeight, previewHeight))
        } else {
            keyboardWithTypedText
        }
    }

    private var keyboardWithTypedText: some View {
        VStack(spacing: isCompact ? 8 : 12) {
            HStack {
                Text(title)
                    .font(.headline)
                if isCompact {
                    typedText
                }
                Spacer()
                if !previewTarget.text.isEmpty {
                    Button("Clear") {
                        previewTarget.text = ""
                    }
                    .font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !isCompact {
                // As tall as typed text from the start: a field that grew with
                // the first letter would move the keyboard under the finger.
                Text(verbatim: " ")
                    .font(.title2)
                    .hidden()
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .leading) { typedText }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(8)
            }

            keyboard
                // The keyboard's own height where there is room for it, less on
                // a short screen, where the controls next to it need their share.
                .frame(
                    minHeight: KeyboardConstants.Preview.minHeight,
                    maxHeight: isCompact ? .infinity : previewHeight
                )
        }
    }

    /// The keyboard, scaled down where its frame is smaller than itself. No
    /// fill behind it: a scaled-down keyboard is narrower than its frame, and a
    /// fill would show as bars on both sides.
    private var keyboard: some View {
        GeometryReader { proxy in
            // The width comes from the proxy, so the preview lays out against
            // its real container instead of the full screen width and the
            // fit-clamp and horizontal position match the extension.
            let content = contentSize(in: proxy.size)
            DataDrivenKeyboardRootView(
                viewModel: previewViewModel,
                overrideWidth: content.width,
                // Pinned to one appearance: hosted in a sheet, system
                // colors would otherwise render at the elevated level
                // the real keyboard never has.
                themeOverride: themeOverride?.frozen(in: appearanceOverride ?? systemColorScheme)
            )
            .frame(width: content.width, height: content.height, alignment: .top)
            // A glass board shows what is behind it, which here would be the
            // settings page in the device's own appearance.
            .background(Color.keyboardBackdropStandIn)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .scaleEffect(Self.fitScale(for: content, in: proxy.size), anchor: .top)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .onChange(of: aspectRatio) { _, newValue in
                previewViewModel.keyAspectRatio = newValue
            }
            .onChange(of: keySpacing) { _, newValue in
                previewViewModel.keySpacing = newValue
            }
            .onChange(of: width) { _, newValue in
                previewViewModel.keyboardWidth = newValue
            }
            .onChange(of: position) { _, newValue in
                previewViewModel.keyboardHorizontalPosition = newValue
            }
            .onAppear {
                previewViewModel.keyAspectRatio = aspectRatio
                previewViewModel.keySpacing = keySpacing
                previewViewModel.keyboardWidth = width
                previewViewModel.keyboardHorizontalPosition = position

                // Wire up preview text target and load definition
                previewViewModel.bindTextInputTarget(previewTarget)
                let languageId = SharedDefaults.store.string(
                    forKey: SettingsKey.selectedLanguageId.rawValue
                ) ?? LanguageSettings.detectSystemLanguage()
                previewViewModel.loadDefinition(for: languageId)
            }
        }
        // Preview the chosen slot's appearance (light/dark) independent of
        // the device; the keyboard resolves its theme from this colorScheme.
        .environment(\.colorScheme, appearanceOverride ?? systemColorScheme)
        .animation(.easeInOut(duration: 0.2), value: aspectRatio)
        .animation(.easeInOut(duration: 0.2), value: width)
        .animation(.easeInOut(duration: 0.2), value: position)
    }

    /// The line being typed, cut off at its start when it gets too long.
    private var typedText: some View {
        Group {
            if previewTarget.text.isEmpty {
                Text("Type on the keyboard below")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .minimumScaleFactor(0.5)
            } else {
                Text(previewTarget.text.components(separatedBy: "\n").last ?? "")
                    .font(isCompact ? .subheadline : .title2)
            }
        }
        .lineLimit(1)
        .truncationMode(.head)
    }
}

#Preview {
    InteractiveKeyboardPreview()
        .padding()
}
