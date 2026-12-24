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

    @StateObject private var previewViewModel = KeyboardViewModel(shouldPersistSettings: false)
    @StateObject private var previewTarget = PreviewTextTarget()

    init(
        aspectRatio: Binding<Double> = .constant(1.0),
        width: Binding<Double> = .constant(DeviceLayout.defaultKeyboardWidth),
        position: Binding<Double> = .constant(0.5)
    ) {
        _aspectRatio = aspectRatio
        _width = width
        _position = position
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
        VStack(spacing: isCompact ? 8 : 12) {
            HStack {
                Text("Preview")
                    .font(.headline)
                if isCompact {
                    typedText
                        .lineLimit(1)
                        .truncationMode(.head)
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
                typedText
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(8)
            }

            GeometryReader { proxy in
                let content = contentSize(in: proxy.size)
                ZStack(alignment: .top) {
                    // No fill: a scaled-down keyboard is narrower than its
                    // frame, and a fill would show as bars on both sides.
                    Color.clear

                    // The proxy width makes the preview lay out against its
                    // real container instead of the full screen width, so the
                    // fit-clamp and horizontal position match the extension.
                    DataDrivenKeyboardRootView(viewModel: previewViewModel, overrideWidth: content.width)
                        .frame(width: content.width, height: content.height, alignment: .top)
                        .scaleEffect(Self.fitScale(for: content, in: proxy.size), anchor: .top)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                        .onChange(of: aspectRatio) { _, newValue in
                            previewViewModel.keyAspectRatio = newValue
                        }
                        .onChange(of: width) { _, newValue in
                            previewViewModel.keyboardWidth = newValue
                        }
                        .onChange(of: position) { _, newValue in
                            previewViewModel.keyboardHorizontalPosition = newValue
                        }
                        .onAppear {
                            previewViewModel.keyAspectRatio = aspectRatio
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
            }
            // The keyboard's own height where there is room for it, less on a
            // short screen, where the controls next to it need their share.
            .frame(
                minHeight: KeyboardConstants.Preview.minHeight,
                maxHeight: isCompact ? .infinity : previewHeight
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .animation(.easeInOut(duration: 0.2), value: aspectRatio)
            .animation(.easeInOut(duration: 0.2), value: width)
            .animation(.easeInOut(duration: 0.2), value: position)
        }
    }

    @ViewBuilder
    private var typedText: some View {
        if previewTarget.text.isEmpty {
            Text("Type on the keyboard below")
                .font(.subheadline)
                .foregroundColor(.secondary)
        } else {
            Text(previewTarget.text)
                .font(isCompact ? .subheadline : .title2)
        }
    }
}

#Preview {
    InteractiveKeyboardPreview()
        .padding()
}
