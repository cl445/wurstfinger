//
//  AspectRatioSettingsView.swift
//  wurstfinger
//
//  Created by Claas Flint on 28.10.25.
//

import SwiftUI

struct AspectRatioSettingsView: View {
    @Binding var aspectRatio: Double

    @AppStorage(SettingsKey.keyboardWidthPoints.rawValue, store: SharedDefaults.store)
    private var keyboardWidth = DeviceLayout.defaultKeyboardWidth

    @AppStorage(SettingsKey.keyboardHorizontalPosition.rawValue, store: SharedDefaults.store)
    private var keyboardHorizontalPosition = DeviceLayout.defaultKeyboardPosition

    var body: some View {
        PreviewSettingsLayout {
            InteractiveKeyboardPreview(aspectRatio: $aspectRatio, width: $keyboardWidth, position: $keyboardHorizontalPosition)
        } controls: {
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Text("Aspect Ratio")
                            .font(.headline)
                        Spacer()
                        TextField("Value", value: $aspectRatio, formatter: NumberFormatter.decimalFormatter(minimum: 1.0, maximum: 1.62))
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 80)
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel("Aspect Ratio")
                    }

                    VStack(spacing: 8) {
                        Slider(value: $aspectRatio, in: 1.0 ... 1.62, step: 0.01)
                            .accessibilityLabel("Aspect Ratio")
                            .accessibilityValue(Text(verbatim: String(format: "%.2f", aspectRatio)))

                        HStack {
                            Text("1.0")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("Square · Default")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("1.5")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("Wide")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("1.62")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("Golden")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    Text(
                        "Adjust the width-to-height ratio of the keys. 1.0 creates square keys (the default), and 1.62 is the golden ratio (widest)."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
        .navigationTitle("Key Aspect Ratio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Reset") {
                    aspectRatio = DeviceLayout.defaultKeyAspectRatio
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        AspectRatioSettingsView(aspectRatio: .constant(1.5))
    }
}
