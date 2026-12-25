//
//  ExpertSettingsView.swift
//  wurstfinger
//
//  Expert settings for tuning gesture recognition parameters.
//  Organized according to the gesture classification decision tree.
//
//  English only by decision: the tuning vocabulary (jitter threshold, angular
//  span, oriented compactness) cannot be reviewed in 22 translations, and this is
//  a diagnostic tool for power users. See docs/localization.md.
//

import SwiftUI

struct ExpertSettingsView: View {
    @AppStorage(SettingsKey.expertModeEnabled.rawValue, store: SharedDefaults.store)
    private var expertModeEnabled = false

    // MARK: - Preprocessing Settings

    @AppStorage(GesturePreprocessorConfiguration.jitterThresholdKey, store: SharedDefaults.store)
    private var jitterThreshold = Double(GesturePreprocessorConfiguration.defaultJitterThreshold)

    @AppStorage(GesturePreprocessorConfiguration.maxJumpDistanceKey, store: SharedDefaults.store)
    private var maxJumpDistance = Double(GesturePreprocessorConfiguration.defaultMaxJumpDistance)

    @AppStorage(GesturePreprocessorConfiguration.smoothingWindowKey, store: SharedDefaults.store)
    private var smoothingWindow = GesturePreprocessorConfiguration.defaultSmoothingWindow

    // MARK: - Classification Settings

    @AppStorage(GestureClassificationThresholds.minSwipeLengthKey, store: SharedDefaults.store)
    private var minSwipeLength = Double(GestureClassificationThresholds.defaultMinSwipeLength)

    @AppStorage(GestureClassificationThresholds.maxReturnRatioKey, store: SharedDefaults.store)
    private var maxReturnRatio = Double(GestureClassificationThresholds.defaultMaxReturnRatio)

    @AppStorage(GestureClassificationThresholds.returnDisplacementStartKey, store: SharedDefaults.store)
    private var returnDisplacementStart = Double(GestureClassificationThresholds.defaultReturnDisplacementStart)

    @AppStorage(GestureClassificationThresholds.returnDisplacementEndKey, store: SharedDefaults.store)
    private var returnDisplacementEnd = Double(GestureClassificationThresholds.defaultReturnDisplacementEnd)

    @AppStorage(GestureClassificationThresholds.minCircularityKey, store: SharedDefaults.store)
    private var minCircularity = Double(GestureClassificationThresholds.defaultMinCircularity)

    @AppStorage(GestureClassificationThresholds.minAngularSpanKey, store: SharedDefaults.store)
    private var minAngularSpan = Double(GestureClassificationThresholds.defaultMinAngularSpan)

    @AppStorage(GestureClassificationThresholds.minTurnConsistencyKey, store: SharedDefaults.store)
    private var minTurnConsistency = Double(GestureClassificationThresholds.defaultMinTurnConsistency)

    @AppStorage(GestureClassificationThresholds.minOrientedCompactnessKey, store: SharedDefaults.store)
    private var minOrientedCompactness = Double(GestureClassificationThresholds.defaultMinOrientedCompactness)

    // MARK: - Layout Settings (read-only, for the key-height indicator)

    @AppStorage(SettingsKey.keyAspectRatio.rawValue, store: SharedDefaults.store)
    private var keyAspectRatio = DeviceLayout.defaultKeyAspectRatio

    @AppStorage(SettingsKey.keyboardWidthPoints.rawValue, store: SharedDefaults.store)
    private var keyboardWidth = DeviceLayout.defaultKeyboardWidth

    /// The key height the user actually sees, derived from the shared layout
    /// metrics resolved from the stored width + aspect-ratio wish. Resolved
    /// unclamped (no container/screen context) so the indicator reflects the
    /// device- and orientation-independent wish, matching the size slider.
    private var effectiveKeyHeight: Double {
        Double(SettingsLayoutMetrics.forStoredWish(width: keyboardWidth, aspectRatio: keyAspectRatio).cellHeight)
    }

    var body: some View {
        Form {
            warningSection

            if expertModeEnabled {
                decisionTreeSection
                preprocessingSection
                tapDetectionSection
                circularDetectionSection
                returnSwipeDetectionSection

                Section {
                    NavigationLink("Gesture Playground") {
                        GesturePlaygroundView()
                    }
                    NavigationLink("Keyboard Health") {
                        KeyboardHealthView()
                    }
                } header: {
                    Label("Tools", systemImage: "hammer.fill")
                }
            }
        }
        .navigationTitle("Expert")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if expertModeEnabled {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Reset") {
                        resetToDefaults()
                    }
                }
            }
        }
    }

    // MARK: - Warning Section

    private var warningSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                        .font(.title2)
                    Text("Advanced Settings")
                        .font(.headline)
                }

                Text("These settings control gesture recognition. Incorrect values can make the keyboard unusable.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Toggle("I understand, show expert settings", isOn: $expertModeEnabled)
                    .tint(.orange)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Decision Tree Overview

    private var decisionTreeSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Classification Decision Tree")
                    .font(.headline)

                VStack(alignment: .leading, spacing: 4) {
                    decisionStep(number: "1", condition: "maxDisplacement < minSwipeLength", result: "Tap", active: true)
                    decisionStep(number: "2", condition: "isCircular (angle + separation)", result: "Circular", active: true)
                    decisionStep(number: "3", condition: "isReturn (ratio + position)", result: "Return-Swipe", active: true)
                    decisionStep(number: "4", condition: "else", result: "Swipe", active: false)
                }
            }
            .padding(.vertical, 4)
        } footer: {
            Text("Gestures are checked in order. The first matching condition determines the type.")
        }
    }

    private func decisionStep(number: String, condition: String, result: String, active: Bool) -> some View {
        HStack(spacing: 8) {
            Text(number)
                .font(.caption.bold())
                .foregroundColor(.white)
                .frame(width: 20, height: 20)
                .background(active ? Color.orange : Color.gray)
                .clipShape(Circle())

            Text(condition)
                .font(.caption.monospaced())
                .foregroundColor(.secondary)

            Spacer()

            Text("→ \(result)")
                .font(.caption.bold())
                .foregroundColor(active ? .primary : .secondary)
        }
    }

    // MARK: - Preprocessing Section

    private var preprocessingSection: some View {
        Section {
            parameterSlider(
                title: "Jitter Threshold",
                value: $jitterThreshold,
                range: GesturePreprocessorConfiguration.jitterThresholdRange,
                step: 0.5,
                unit: "pt",
                description: "Points closer than this are merged. Removes finger micro-movements."
            )

            parameterSlider(
                title: "Max Jump Distance",
                value: $maxJumpDistance,
                range: GesturePreprocessorConfiguration.maxJumpDistanceRange,
                step: 5,
                unit: "pt",
                description: "Points further apart are removed as glitches."
            )

            Stepper(value: $smoothingWindow, in: GesturePreprocessorConfiguration.smoothingWindowRange, step: 2) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Smoothing Window")
                        Spacer()
                        Text("\(smoothingWindow)")
                            .foregroundColor(.secondary)
                    }
                    Text("Larger = smoother path, but may lose quick direction changes.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        } header: {
            Label("Step 0: Preprocessing", systemImage: "waveform.path")
        } footer: {
            Text("Raw touch data is cleaned before classification. These settings affect all gesture types.")
        }
    }

    // MARK: - Tap Detection Section

    private var tapDetectionSection: some View {
        Section {
            parameterSlider(
                title: "Min Swipe Length",
                value: $minSwipeLength,
                range: GestureClassificationThresholds.minSwipeLengthRange,
                step: 5,
                unit: "pt",
                description: "maxDisplacement below this = Tap. Above = continues to Step 2."
            )

            // Visual indicator
            HStack {
                Text("Key height: \(Int(effectiveKeyHeight.rounded()))pt")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text("Threshold: \(Int(minSwipeLength / effectiveKeyHeight * 100))% of key")
                    .font(.caption)
                    .foregroundColor(.orange)
            }
        } header: {
            Label("Step 1: Tap Detection", systemImage: "hand.tap")
        } footer: {
            Text("If the finger didn't move far enough, it's a tap. Otherwise, check for circular gesture.")
        }
    }

    // MARK: - Circular Detection Section

    private var circularDetectionSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("All three conditions must be true:")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
            }

            parameterSlider(
                title: "Min Angular Span",
                value: $minAngularSpan,
                range: GestureClassificationThresholds.minAngularSpanRange,
                step: .pi / 8,
                unit: "°",
                description: "Total angle traversed around centroid must exceed \(Int(minAngularSpan * 180 / .pi))°."
            )

            parameterSlider(
                title: "Min Circularity",
                value: $minCircularity,
                range: GestureClassificationThresholds.minCircularityRange,
                step: 0.05,
                unit: "",
                description: "How uniform the radii are (1.0 = perfect circle). Spirals have lower values."
            )

            parameterSlider(
                title: "Min Turn Consistency",
                value: $minTurnConsistency,
                range: GestureClassificationThresholds.minTurnConsistencyRange,
                step: 0.05,
                unit: "",
                description: "How consistently the path turns in one direction. "
                    + "1.0 = all turns same direction (circle), 0.5 = half each (return-swipe)."
            )

            parameterSlider(
                title: "Min Oriented Compactness",
                value: $minOrientedCompactness,
                range: GestureClassificationThresholds.minOrientedCompactnessRange,
                step: 0.05,
                unit: "",
                description: "Width/length ratio along principal axis. 1.0 = square, 0 = line. Filters out narrow arcs."
            )
        } header: {
            Label("Step 2: Circular Detection", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
        } footer: { Text(
            // swiftlint:disable:next line_length
            "Distinguishes circles (for uppercase) from return-swipes. Turn Consistency detects direction reversals, Oriented Compactness filters narrow arcs."
        )
        }
    }

    // MARK: - Return-Swipe Detection Section

    private var returnSwipeDetectionSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Both conditions must be true:")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
            }

            parameterSlider(
                title: "Max Return Ratio",
                value: $maxReturnRatio,
                range: GestureClassificationThresholds.maxReturnRatioRange,
                step: 0.05,
                unit: "",
                description: "chord/path ratio must be below \(String(format: "%.0f%%", maxReturnRatio * 100)). Low ratio = finger returned to start."
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Displacement Range")
                    .font(.body)

                HStack {
                    Text(String(format: "%.0f%%", returnDisplacementStart * 100))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Slider(
                        value: $returnDisplacementStart,
                        in: GestureClassificationThresholds.returnDisplacementStartRange,
                        step: 0.05
                    )
                    .accessibilityLabel("Displacement range start")
                    .accessibilityValue(Text(verbatim: String(format: "%.0f%%", returnDisplacementStart * 100)))
                    Text("Start")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text(String(format: "%.0f%%", returnDisplacementEnd * 100))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Slider(
                        value: $returnDisplacementEnd,
                        in: GestureClassificationThresholds.returnDisplacementEndRange,
                        step: 0.05
                    )
                    .accessibilityLabel("Displacement range end")
                    .accessibilityValue(Text(verbatim: String(format: "%.0f%%", returnDisplacementEnd * 100)))
                    Text("End")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Text(
                    // swiftlint:disable:next line_length
                    "Max displacement must occur between \(Int(returnDisplacementStart * 100))% and \(Int(returnDisplacementEnd * 100))% of the path (not at the very end)."
                )
                .font(.caption)
                .foregroundColor(.secondary)
            }
            .padding(.vertical, 4)
        } header: {
            Label("Step 3: Return-Swipe Detection", systemImage: "arrow.uturn.backward")
        } footer: { Text(
            // swiftlint:disable:next line_length
            "If the finger went out and came back (low return ratio) with max displacement in the middle of the path, it's a return-swipe. Otherwise, it's a normal swipe."
        )
        }
    }

    // MARK: - Helpers

    private func parameterSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        unit: String,
        description: String
    ) -> some View {
        let valueText = if unit == "°" {
            "\(Int(value.wrappedValue * 180 / .pi))°"
        } else if unit.isEmpty {
            String(format: "%.2f", value.wrappedValue)
        } else {
            String(format: "%.1f %@", value.wrappedValue, unit)
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                Text(verbatim: valueText)
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }

            Slider(value: value, in: range, step: step)
                .accessibilityLabel(Text(verbatim: title))
                .accessibilityValue(Text(verbatim: valueText))

            Text(description)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func resetToDefaults() {
        // Preprocessing
        jitterThreshold = Double(GesturePreprocessorConfiguration.defaultJitterThreshold)
        maxJumpDistance = Double(GesturePreprocessorConfiguration.defaultMaxJumpDistance)
        smoothingWindow = GesturePreprocessorConfiguration.defaultSmoothingWindow

        // Classification
        minSwipeLength = Double(GestureClassificationThresholds.defaultMinSwipeLength)
        maxReturnRatio = Double(GestureClassificationThresholds.defaultMaxReturnRatio)
        returnDisplacementStart = Double(GestureClassificationThresholds.defaultReturnDisplacementStart)
        returnDisplacementEnd = Double(GestureClassificationThresholds.defaultReturnDisplacementEnd)
        minCircularity = Double(GestureClassificationThresholds.defaultMinCircularity)
        minAngularSpan = Double(GestureClassificationThresholds.defaultMinAngularSpan)
        minTurnConsistency = Double(GestureClassificationThresholds.defaultMinTurnConsistency)
        minOrientedCompactness = Double(GestureClassificationThresholds.defaultMinOrientedCompactness)
    }
}

#Preview {
    NavigationStack {
        ExpertSettingsView()
    }
}
