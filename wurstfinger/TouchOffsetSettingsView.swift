//
//  TouchOffsetSettingsView.swift
//  wurstfinger
//
//  Settings subpage for the learned touch-offset correction (spec §6):
//  the master toggle, a compact explicit hand-posture choice that selects the
//  active learning regime (§6.3), a visualization of the learned per-key offsets
//  read from the persisted snapshot, a link to the statistics subpage, and reset
//  controls. All data is local; the visualization shows the last persisted
//  snapshot (§5.1).
//

import CoreGraphics
import SwiftUI

struct TouchOffsetSettingsView: View {
    @AppStorage(SettingsKey.isTouchOffsetEnabled.rawValue, store: SharedDefaults.store)
    private var isEnabled = false
    @AppStorage(SettingsKey.isSwipeBiasEnabled.rawValue, store: SharedDefaults.store)
    private var isSwipeBiasEnabled = false

    /// The user's explicit hand posture — a real decision that selects the
    /// active learning regime, not just a view filter (§3.1/§6.3).
    @AppStorage(SettingsKey.touchOffsetPosture.rawValue, store: SharedDefaults.store)
    private var posture: PostureClass = .oneThumbRight
    @AppStorage(SettingsKey.utilityColumnLeading.rawValue, store: SharedDefaults.store)
    private var isUtilityColumnLeading = false
    @ReportedFullAccess private var fullAccessStatus
    @Environment(\.scenePhase) private var scenePhase
    @State private var snapshot: TouchOffsetSnapshot = .empty()
    @State private var swipeSnapshot: SwipeBiasSnapshot = .empty()
    @State private var showResetDialog = false

    private let store = TouchOffsetStore(defaults: SharedDefaults.store)
    private let swipeStore = SwipeBiasStore(defaults: SharedDefaults.store)
    private let telemetryStore = GestureTelemetryStore(defaults: SharedDefaults.store)

    /// The page shows the portrait profile; typing in landscape is learned
    /// separately and only shows up in what a reset clears.
    private var regime: TouchRegime {
        TouchRegime(orientation: .portrait, posture: posture, isUtilityColumnLeading: isUtilityColumnLeading)
    }

    private var arrangement: GridArrangement? {
        StandardArrangements.grid3x3[isUtilityColumnLeading ? .portraitUtilityLeft : .portrait]
    }

    private var regimeKeys: [String: KeyOffsetState] {
        snapshot.regimes[regime.key] ?? [:]
    }

    private var tapCount: Int {
        regimeKeys.values.reduce(0) { $0 + $1.tapCount }
    }

    private var swipeCount: Int {
        (swipeSnapshot.regimes[regime.key] ?? [:]).values.reduce(0) { $0 + $1.swipeCount }
    }

    private var hasPostureData: Bool {
        let regimeKeys = TouchRegime.keys(for: posture)
        return !regimeKeys.isDisjoint(with: snapshot.regimes.keys)
            || !regimeKeys.isDisjoint(with: swipeSnapshot.regimes.keys)
    }

    var body: some View {
        Form {
            Section {
                Toggle("Correct my typing", isOn: $isEnabled)
            } footer: {
                // One literal, never a `+` concatenation: only a literal binds to `Text`'s
                // `LocalizedStringKey` overload, so a concatenated footer would be
                // untranslatable and would render its markdown as raw asterisks.
                // swiftlint:disable line_length
                Text(
                    "Learns where you tend to tap each key and quietly adjusts the touch targets to match. Everything is learned **on this device** and never leaves it."
                )
                // swiftlint:enable line_length
            }

            Section {
                Toggle("Correct my swipes", isOn: $isSwipeBiasEnabled)
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    // swiftlint:disable line_length
                    Text(
                        "Learns the angle by which your swipes tend to miss their direction and rotates them back, so a swipe close to the next direction still types what you meant."
                    )
                    // swiftlint:enable line_length
                    if swipeCount > 0 {
                        Text("Swipes learned for this posture: \(swipeCount).")
                    }
                }
            }

            if isEnabled || isSwipeBiasEnabled, fullAccessStatus == .probablyOff {
                Section {
                    // swiftlint:disable line_length
                    Label(
                        "Without Full Access the keyboard still learns, but it cannot show here what it has learned. Enable it in **Settings › Wurstfinger › Keyboards › Wurstfinger › Allow Full Access**.",
                        systemImage: "info.circle"
                    )
                    // swiftlint:enable line_length
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            Section {
                Picker("How do you type?", selection: $posture) {
                    Text("One hand — right thumb").tag(PostureClass.oneThumbRight)
                    Text("One hand — left thumb").tag(PostureClass.oneThumbLeft)
                    Text("Two thumbs").tag(PostureClass.twoThumb)
                }
            } footer: {
                // swiftlint:disable line_length
                Text(
                    "Wurstfinger keeps a **separate** profile per posture, because a thumb reaching across the keyboard lands differently than two thumbs. A wrong choice can nudge keys the wrong way, so this isn't auto-detected."
                )
                // swiftlint:enable line_length
            }

            Section {
                OffsetMapView(arrangement: arrangement, offsets: learnedOffsets, sampleCount: sampleCount)
                    .frame(height: 230)
                    .padding(.vertical, 4)
            } header: {
                Text("Learned adjustments")
            } footer: {
                // Two `Text`s rather than one with a ternary: each branch stays a bare
                // literal and therefore a `LocalizedStringKey`.
                if tapCount > 0 {
                    Text(
                        "Taps learned for this posture: \(tapCount). The red arrow shows where you tend to hit each key; fainter means less data."
                    )
                } else {
                    Text("No data yet for this posture — type this way and the keyboard learns it.")
                }
            }

            Section {
                NavigationLink("Statistics") {
                    TouchOffsetStatsView(regimeKey: regime.key)
                }
            } footer: {
                Text("See whether correction is helping and the per-gesture correction rates.")
            }

            Section {
                Button("Reset this posture", role: .destructive) {
                    store.reset(regimeKeys: TouchRegime.keys(for: posture))
                    swipeStore.reset(regimeKeys: TouchRegime.keys(for: posture))
                    telemetryStore.reset(regimeKeys: TouchRegime.keys(for: posture))
                    reload()
                }
                .disabled(!hasPostureData)
                Button("Reset everything", role: .destructive) {
                    showResetDialog = true
                }
            }
        }
        .navigationTitle("Touch Correction")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        .refreshable { reload() }
        // The user types elsewhere and comes back to a page that is still open.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reload() }
        }
        .confirmationDialog("Reset all learned corrections?", isPresented: $showResetDialog, titleVisibility: .visible) {
            Button("Reset everything", role: .destructive) {
                store.resetAll()
                swipeStore.resetAll()
                telemetryStore.resetAll()
                reload()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var learnedOffsets: [String: CGVector] {
        TouchOffsetModel(regime: regime, snapshot: snapshot).allOffsets()
    }

    private func sampleCount(_ keyId: String) -> Int {
        regimeKeys[keyId]?.count ?? 0
    }

    private func reload() {
        snapshot = store.load()
        swipeSnapshot = swipeStore.load()
    }
}

/// Read-only statistics subpage (§8/§13): the A/B proxy metric and the
/// per-gesture correction rates for the active posture. Loaded fresh from the
/// persisted telemetry snapshot on appear.
private struct TouchOffsetStatsView: View {
    let regimeKey: String

    @Environment(\.scenePhase) private var scenePhase
    @State private var telemetry: TelemetrySnapshot = .empty()
    private let telemetryStore = GestureTelemetryStore(defaults: SharedDefaults.store)

    private var counterfactual: CounterfactualMetric {
        telemetry.counterfactual[regimeKey] ?? CounterfactualMetric()
    }

    var body: some View {
        Form {
            Section {
                if counterfactual.taps == 0 {
                    Text("No taps recorded yet — keep typing with this posture.")
                        .foregroundStyle(.secondary)
                } else {
                    let helping = counterfactual.errorRateWith <= counterfactual.errorRateWithout
                    rateRow("With correction", counterfactual.errorRateWith, tint: helping ? .green : .red)
                    rateRow("Without correction", counterfactual.errorRateWithout, tint: .secondary)
                }
            } header: {
                Text("Error rate")
            } footer: {
                // swiftlint:disable line_length
                Text(
                    "Estimated share of taps you deleted **with** the correction, and what it would have been **without** it. Lower with the correction means it helps. (\(counterfactual.taps) taps · \(counterfactual.caught) errors prevented · \(counterfactual.caused) errors caused)"
                )
                // swiftlint:enable line_length
            }

            if let classes = telemetry.classes[regimeKey], !classes.isEmpty {
                Section {
                    ForEach(classes.keys.sorted(), id: \.self) { key in
                        if let stats = classes[key] {
                            LabeledContent {
                                Text("\(percent(stats.correctionRate)) · \(stats.total)")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            } label: {
                                Text(gestureName(key))
                            }
                        }
                    }
                } header: {
                    Text("Gesture correction rates")
                } footer: {
                    // swiftlint:disable line_length
                    Text(
                        "How often each gesture class gets corrected (rate · sample count). A high rate hints at a mis-tuned threshold for that gesture."
                    )
                    // swiftlint:enable line_length
                }
            } else {
                Section {
                    Text("No gesture data yet for this posture.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        .refreshable { reload() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reload() }
        }
    }

    private func reload() {
        telemetry = telemetryStore.load()
    }

    /// Display name of a telemetry class key. Arrows stand for the directions,
    /// so there is one phrase to translate instead of ten.
    private func gestureName(_ classKey: String) -> LocalizedStringKey {
        switch classKey {
        case "tap": "Tap"
        case "longPress": "Long press"
        case "returnSwipe": "Return swipe"
        case "circle.clockwise": "Circle \("↻")"
        case "circle.counterclockwise": "Circle \("↺")"
        case "swipe.swipeUp": "Swipe \("↑")"
        case "swipe.swipeDown": "Swipe \("↓")"
        case "swipe.swipeLeft": "Swipe \("←")"
        case "swipe.swipeRight": "Swipe \("→")"
        case "swipe.swipeUpLeft": "Swipe \("↖")"
        case "swipe.swipeUpRight": "Swipe \("↗")"
        case "swipe.swipeDownLeft": "Swipe \("↙")"
        case "swipe.swipeDownRight": "Swipe \("↘")"
        default: "\(classKey)"
        }
    }

    private func rateRow(_ title: LocalizedStringKey, _ rate: Double, tint: Color) -> some View {
        LabeledContent(title) {
            Text(percent(rate))
                .foregroundStyle(tint)
                .monospacedDigit()
        }
    }

    private func percent(_ rate: Double) -> String {
        rate.formatted(.percent.precision(.fractionLength(1)))
    }
}

/// Draws the keyboard grid with a red arrow per key from its true center to the
/// learned (shifted) point; opacity encodes confidence (sample count).
private struct OffsetMapView: View {
    let arrangement: GridArrangement?
    let offsets: [String: CGVector]
    let sampleCount: (String) -> Int

    var body: some View {
        Canvas { context, size in
            guard let arrangement else { return }
            let cells = GridLayoutSolver.solve(arrangement)
            let columns = CGFloat(max(arrangement.columns, 1))
            let rows = CGFloat(max(GridLayoutSolver.rowCount(arrangement), 1))
            let cellW = size.width / columns
            let cellH = size.height / rows

            for cell in cells {
                let rect = CGRect(
                    x: CGFloat(cell.column) * cellW,
                    y: CGFloat(cell.row) * cellH,
                    width: CGFloat(cell.columnSpan) * cellW,
                    height: CGFloat(cell.rowSpan) * cellH
                ).insetBy(dx: 2, dy: 2)
                context.fill(
                    Path(roundedRect: rect, cornerRadius: 5),
                    with: .color(.secondary.opacity(0.12))
                )

                let center = CGPoint(x: rect.midX, y: rect.midY)
                guard let offset = offsets[cell.keyId], offset.dx != 0 || offset.dy != 0 else { continue }
                let opacity = min(Double(sampleCount(cell.keyId)) / 20.0, 1.0)

                // True center crosshair.
                var cross = Path()
                cross.move(to: CGPoint(x: center.x - 3, y: center.y))
                cross.addLine(to: CGPoint(x: center.x + 3, y: center.y))
                cross.move(to: CGPoint(x: center.x, y: center.y - 3))
                cross.addLine(to: CGPoint(x: center.x, y: center.y + 3))
                context.stroke(cross, with: .color(.secondary.opacity(0.45)), lineWidth: 1)

                // Arrow to the learned point.
                let end = CGPoint(x: center.x + offset.dx * cellW, y: center.y + offset.dy * cellH)
                var line = Path()
                line.move(to: center)
                line.addLine(to: end)
                context.stroke(line, with: .color(.red.opacity(opacity)), lineWidth: 2)
                context.fill(
                    Path(ellipseIn: CGRect(x: end.x - 3, y: end.y - 3, width: 6, height: 6)),
                    with: .color(.red.opacity(opacity))
                )
            }
        }
        .accessibilityLabel("Learned touch-offset map")
    }
}
