//
//  KeySpacingSettingsView.swift
//  wurstfinger
//
//  Settings page for the gap between the drawn keys.
//

import SwiftUI

struct KeySpacingSettingsView: View {
    @AppStorage(SettingsKey.keySpacing.rawValue, store: SharedDefaults.store)
    private var keySpacing = DeviceLayout.defaultKeySpacing

    @AppStorage(SettingsKey.keyAspectRatio.rawValue, store: SharedDefaults.store)
    private var keyAspectRatio = DeviceLayout.defaultKeyAspectRatio

    @AppStorage(SettingsKey.keyboardWidthPoints.rawValue, store: SharedDefaults.store)
    private var keyboardWidth = DeviceLayout.defaultKeyboardWidth

    @AppStorage(SettingsKey.keyboardHorizontalPosition.rawValue, store: SharedDefaults.store)
    private var keyboardHorizontalPosition = DeviceLayout.defaultKeyboardPosition

    static func label(for spacing: Double) -> String {
        "\(Int(spacing.rounded())) pt"
    }

    /// What this keyboard size allows. The slider ends here, so no part of it
    /// is without effect; a larger stored wish is kept until it is moved.
    private var maxSpacing: Double {
        Double(SettingsLayoutMetrics.forStoredWish(width: keyboardWidth, aspectRatio: keyAspectRatio).maxKeySpacing)
    }

    private var effectiveSpacing: Binding<Double> {
        Binding(get: { min(keySpacing, maxSpacing) }, set: { keySpacing = $0 })
    }

    var body: some View {
        PreviewSettingsLayout {
            InteractiveKeyboardPreview(
                aspectRatio: $keyAspectRatio,
                width: $keyboardWidth,
                position: $keyboardHorizontalPosition
            )
        } controls: {
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Text("Key Spacing")
                            .font(.headline)
                        Spacer()
                        Text(verbatim: Self.label(for: effectiveSpacing.wrappedValue))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                    // The slider below reads out both.
                    .accessibilityHidden(true)

                    Slider(value: effectiveSpacing, in: 0 ... maxSpacing, step: 1) {
                        Text("Key Spacing")
                    } minimumValueLabel: {
                        Text(verbatim: "0")
                    } maximumValueLabel: {
                        Text(verbatim: "\(Int(maxSpacing))")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .accessibilityValue(Self.label(for: effectiveSpacing.wrappedValue))

                    // swiftlint:disable line_length
                    Text(
                        "Changes only how large the keys are drawn. Every key stays in its place, and a tap in a gap still counts for the nearest key. For a surface without any gaps, also set the corner radius of your theme to 0."
                    )
                    // swiftlint:enable line_length
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16)
            }
        }
        .navigationTitle("Key Spacing")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Reset") {
                    keySpacing = DeviceLayout.defaultKeySpacing
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        KeySpacingSettingsView()
    }
}
