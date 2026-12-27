//
//  KeyView.swift
//  Wurstfinger
//
//  Generic key view that renders any KeyDefinition with style-based appearance
//  and full gesture recognition.
//

import SwiftUI

/// Snapshot of the user settings a key needs to render, read once in
/// `DataDrivenKeyboardRootView` and passed down by value.
///
/// The whole keyboard holds one defaults observation per setting, and the
/// ~100 key views a mode builds hold none: the root re-renders when a
/// setting changes and hands every key the fresh values.
///
/// Colors are not in here: the resolved theme travels through the
/// `\.keyboardTheme` environment instead, because it also has to reach the
/// board background that sits outside any key.
struct KeyRenderSettings: Equatable {
    /// Decides whether assistive technologies are offered the cut-all action.
    var isCutAllEnabled = false
    var areLetterLabelsHidden = false
    var areStandardSymbolLabelsHidden = false
    var areExtraSymbolLabelsHidden = false
    var longPressType: LongPressType = .off

    /// The values a key renders with when nothing is stored yet. Single source
    /// for those defaults: `DataDrivenKeyboardRootView` initializes its
    /// `@AppStorage` wrappers from it, so the snapshot a test or preview builds
    /// with `KeyRenderSettings()` cannot drift from what an untouched
    /// installation actually renders.
    static let stock = KeyRenderSettings()
}

/// Generic key view that renders any `KeyDefinition`.
///
/// Visual appearance is driven by `key.style`. Hints derive directly from
/// `key.bindings`, so only the gestures actually defined on a key are shown.
/// Keys with a `slideType` (space, delete) use `SlideGestureHandler` for
/// continuous drag tracking. All other keys use `KeyGestureRecognizer` for
/// swipe/tap/circular gesture classification.
struct KeyView: View {
    let key: KeyDefinition
    let onGesture: (KeyDefinition, GestureClassification) -> Void
    var onTouchDown: (() -> Void)?
    var onSlide: ((KeyDefinition, SlidePhase) -> Void)?
    /// Handles a long press on this key; returns whether it dispatched an
    /// action (a handled long press consumes the touch). Long-press detection
    /// only runs when this is set and the user setting is enabled.
    var onLongPress: ((KeyDefinition, LongPressType) -> Bool)?
    /// Shared swipe-trail collector, supplied by `KeyboardGridView`. Forwarded
    /// to whichever gesture modifier this key uses; nil means no trail
    /// (previews, tests).
    var gestureTrail: GestureTrailRecorder?
    var spanRatio: CGFloat = 1.0

    /// Inset between the full touch cell and the key's visible bounds. The cell
    /// supplied by `KeyboardGridLayout` extends halfway into the gap toward each
    /// neighbour so there are no dead zones, and this inset leaves the visible
    /// gap. Negative where the key is drawn beyond the cell — see
    /// `KeyboardGridLayout.keyInsets`. Defaults to zero.
    var visualInset: EdgeInsets = .init()

    /// Relates the touch cell to the key's nominal place. Its compensation
    /// moves the drawn key back when Key-Target-Resizing shifted the cell. It
    /// is separate from `visualInset` because the touch target follows that one
    /// and must not follow this.
    var touchGeometry = KeyTouchGeometry()

    @State private var isActive = false

    /// User settings affecting key rendering, injected by `KeyboardGridView`
    /// (ultimately read once in `DataDrivenKeyboardRootView`) — see
    /// `KeyRenderSettings`. No default, for the same reason as `metrics`: a
    /// defaulted snapshot would let a missing injection compile and silently
    /// render stock settings (labels shown, long press off) instead of
    /// failing the build.
    let settings: KeyRenderSettings

    /// Resolved once in `DataDrivenKeyboardRootView` and injected here — key
    /// views never resolve theme data themselves.
    @Environment(\.keyboardTheme) private var theme

    /// Resolved layout metrics injected by `KeyboardGridView` (same reasoning
    /// as there: an `@AppStorage` read desynchronizes from the width path
    /// when the view model is configured programmatically). Feeds the gesture
    /// classification geometry and the font scaling. No default: every caller
    /// must pass the resolved metrics explicitly so a `.reference` fallback can
    /// never silently mask a wiring gap (production sites already do).
    var metrics: KeyboardLayoutMetrics

    /// Short language label (e.g. "DE") shown on the switch key, and whether to
    /// show it. Driven by the active keyboard locale via `KeyboardViewModel`
    /// (threaded through `KeyboardGridView`) rather than re-derived from shared
    /// defaults, so the hint stays correct even when startup loads a pinned
    /// language whose id differs from the stored selection.
    var languageLabel: String = ""
    var isLanguageLabelShown: Bool = false

    /// Whether the label of `binding` should be drawn, honouring the user's
    /// label-visibility toggles (numbers and functional keys always show).
    private func isLabelVisible(_ binding: KeyBinding) -> Bool {
        LabelCategory.of(binding).isVisible(
            areLetterLabelsHidden: settings.areLetterLabelsHidden,
            areStandardSymbolLabelsHidden: settings.areStandardSymbolLabelsHidden,
            areExtraSymbolLabelsHidden: settings.areExtraSymbolLabelsHidden
        )
    }

    /// Maps emoji labels to SF Symbol names for utility keys.
    private static let sfSymbolMap: [String: String] = [
        "🌐": "globe",
        "⌫": "delete.backward",
        "↵": "return",
    ]

    var body: some View {
        keyContent
    }

    @ViewBuilder
    private var keyContent: some View {
        let base = keyStack
            // Inset the drawn key from the touch cell by `visualInset`: the cell
            // itself extends into the inter-key gaps (see
            // KeyboardGridLayout.keyInsets).
            .padding(visualInset)
            .padding(touchGeometry.resizingCompensation)
            // Fill the cell frame imposed by KeyboardGridLayout. The layout sizes
            // rows from the same effective key height, so single-row keys are
            // unchanged while a spanning key (e.g. landscape return) grows to cover
            // multiple rows.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityIdentifier(key.id)
            .accessibilityAddTraits(.isButton)
            .modifier(KeyAccessibilityActions(
                key: key, isCutAllEnabled: settings.isCutAllEnabled, onGesture: onGesture
            ))
            // The whole cell is the touch target, and adjacent cells tile the
            // surface with no gaps. At the keyboard's edge a key may be drawn
            // beyond its cell; the target follows, so all of it takes touches.
            .contentShape(TouchTarget(keyInsets: visualInset))
            // Pin the key's alignment/padding surface to physical LTR so the
            // directional hints (`hintAlignments` / `hintEdgePadding`, which use
            // semantic leading/trailing) always match the physical swipe
            // directions — even when a host renders this key under an RTL locale
            // (e.g. KeyboardShowcaseView / AppStoreScreenshotView for localized
            // screenshots, or SwiftUI previews). Defense-in-depth alongside the
            // root pin in DataDrivenKeyboardRootView; nested identical pins are
            // harmless.
            .environment(\.layoutDirection, .leftToRight)

        if usesSlideGesture {
            base.modifier(SlideGestureHandler(
                slideType: key.slideType,
                onSlide: { phase in onSlide?(key, phase) },
                onTouchDown: { onTouchDown?() },
                onLongPress: longPressHandler,
                trail: gestureTrail,
                isActive: $isActive
            ))
        } else {
            base.modifier(KeyGestureRecognizer(
                onGestureRecognized: { classification in
                    onGesture(key, classification)
                },
                onTouchDown: { onTouchDown?() },
                // Account for the spanned cell: a multi-row/-column key is not
                // 1×1, so scale the rendered cell aspect ratio (from the same
                // metrics that size the cell) by columnSpan/rowSpan (spanRatio)
                // to classify swipes against the real geometry.
                aspectRatio: metrics.cellAspectRatio * spanRatio,
                touchGeometry: touchGeometry,
                onLongPress: longPressHandler,
                trail: gestureTrail,
                isActive: $isActive
            ))
        }
    }

    // MARK: - Style

    /// Primary text shown on the key. Falls back to the binding label or the
    /// key id (so unconfigured keys are still visible during development).
    var primaryLabel: String {
        if let tap = key.bindings[.tap] {
            return tap.label
        }
        return key.id
    }

    var accessibilityLabel: String {
        if let tap = key.bindings[.tap], let custom = tap.accessibilityLabel {
            return custom
        }
        return primaryLabel
    }

    /// Base font size derived from the visual style.
    static func baseFontSize(for style: KeyStyle) -> CGFloat {
        switch style {
        case .primary:
            KeyboardConstants.FontSizes.mainLabelBaseSize
        case .secondary:
            KeyboardConstants.FontSizes.hintBaseSize
        case .utility:
            KeyboardConstants.FontSizes.utilityLabel
        case .spacebar:
            KeyboardConstants.FontSizes.defaultLabel
        case .accent:
            KeyboardConstants.FontSizes.mainLabelBaseSize
        }
    }

    /// Font size for a label whose reference size is `base`, scaled to the
    /// drawn key and clamped both for readability and against the key.
    /// Pure and `internal` so the "never wider than its key" relationship can
    /// be locked by a test.
    static func clampedFontSize(
        base: CGFloat,
        metrics: KeyboardLayoutMetrics,
        minimum: CGFloat,
        maximum: CGFloat,
        cellFraction: CGFloat
    ) -> CGFloat {
        let scaled = min(max(base * metrics.fontScale, minimum), maximum)
        return min(scaled, metrics.keyWidth * cellFraction)
    }

    /// Scaled font size proportional to the drawn key's height
    /// (`metrics.fontScale` is that height over the reference key height).
    private var scaledFontSize: CGFloat {
        Self.clampedFontSize(
            base: Self.baseFontSize(for: key.style),
            metrics: metrics,
            minimum: KeyboardConstants.FontSizes.mainLabelMinSize,
            maximum: KeyboardConstants.FontSizes.mainLabelMaxSize,
            cellFraction: KeyboardConstants.FontSizes.mainLabelMaxCellFraction
        )
    }

    /// Scaled hint font size proportional to the drawn key's height.
    private var scaledHintFontSize: CGFloat {
        Self.clampedFontSize(
            base: KeyboardConstants.FontSizes.hintBaseSize,
            metrics: metrics,
            minimum: KeyboardConstants.FontSizes.hintMinSize,
            maximum: KeyboardConstants.FontSizes.hintMaxSize,
            cellFraction: KeyboardConstants.FontSizes.hintMaxCellFraction
        )
    }

    /// Whether the key should be rendered as an icon-only key (no text label).
    static func isIconOnly(style: KeyStyle) -> Bool {
        style == .utility
    }

    // MARK: - Gesture Selection

    /// Whether this key uses slide gesture handling instead of standard
    /// gesture classification.
    private var usesSlideGesture: Bool {
        key.slideType != .none
    }

    /// Long-press handler for the gesture recognizer, or nil when the
    /// setting is off or no handler is wired up (preview contexts).
    private var longPressHandler: (() -> Bool)? {
        guard settings.longPressType != .off, let onLongPress else { return nil }
        return { onLongPress(key, settings.longPressType) }
    }

    // MARK: - View Construction

    /// Whether this key should render as native Liquid Glass (iOS 26 with a
    /// glass key surface). The glass then wraps the label layer directly, so
    /// the label stays crisp and picks up glass vibrancy — applying it to a
    /// separate background layer instead blurs the label.
    ///
    /// One surface style decides this for pressed and unpressed alike, so the
    /// subtree structure stays stable across a key press. (Two independent
    /// fills used to allow a half-glass state; nothing changes for the shipped
    /// Liquid Glass theme, where both fills were the material anyway.)
    private var usesNativeGlass: Bool {
        if #available(iOS 26.0, *) { return theme.hasGlassKeys }
        return false
    }

    /// Glass keys on a system without native Liquid Glass — only reachable
    /// before iOS 26.
    private var usesGlassFallback: Bool {
        theme.hasGlassKeys && !usesNativeGlass
    }

    /// A subtle neutral tint on the glass, so the keys gain a bit of presence
    /// and stand out from the backdrop instead of reading as fully clear glass
    /// — while staying native Liquid Glass that blends with the system row.
    ///
    /// `internal` so the theme gallery's swatch renders glass through the same
    /// constant; a copy of the literal there would silently desynchronize the
    /// moment this value is retuned.
    static let glassTint = Color.gray.opacity(0.12)

    /// The stacked key layers. Native glass wraps the label/hint content with
    /// `glassEffect` (label as content = crisp); every other style keeps the
    /// pre-engine order of a background layer beneath the labels.
    ///
    /// The glass branch has to claim the whole cell itself. The other branch
    /// gets that for free from `background`, whose `RoundedRectangle` is a
    /// flexible shape, but glass is applied to the content — and the content of
    /// a key without swipe hints is only its glyph, or for the space bar
    /// nothing at all. Without the frame the pane shrinks to the glyph and the
    /// space bar disappears entirely.
    @ViewBuilder
    private var keyStack: some View {
        if usesNativeGlass, #available(iOS 26.0, *) {
            ZStack {
                label
                hintOverlay
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassEffect(.regular.tint(Self.glassTint), in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        } else {
            ZStack {
                background
                label
                hintOverlay
            }
        }
    }

    @ViewBuilder
    private var background: some View {
        let shape = RoundedRectangle(cornerRadius: theme.cornerRadius)
        if usesGlassFallback {
            // Reached only before iOS 26 (native glass takes the other branch):
            // the bar material with a hairline border, pixel-identical to the
            // pre-engine Liquid Glass rendering.
            filled(shape, with: .bar)
        } else {
            filled(shape, with: isActive ? theme.keyColorActive : theme.keyColor)
        }
    }

    /// Fills `shape` and overlays the theme's hairline border when it has one.
    /// A theme without a border (Classic) gets no overlay in the view tree at
    /// all, so it renders exactly as before the theme engine.
    @ViewBuilder
    private func filled(_ shape: RoundedRectangle, with fill: some ShapeStyle) -> some View {
        if let border = theme.keyBorder, theme.keyBorderWidth > 0 {
            shape.fill(fill)
                .overlay(shape.strokeBorder(border, lineWidth: theme.keyBorderWidth))
        } else {
            shape.fill(fill)
        }
    }

    /// Center label color: utility glyphs may differ from letter keys.
    private var labelColor: Color {
        key.style == .utility ? theme.utilityLabel : theme.mainLabel
    }

    @ViewBuilder
    private var label: some View {
        if key.style == .spacebar {
            // Spacebar renders blank — label is purely for accessibility.
            EmptyView()
        } else if let tap = key.bindings[.tap], !isLabelVisible(tap) {
            // The centre label is hidden by the label-visibility setting.
            EmptyView()
        } else {
            let font = Font.system(size: scaledFontSize, weight: .semibold, design: .rounded)
            if let sfName = Self.sfSymbolMap[primaryLabel] {
                Image(systemName: sfName)
                    .font(font)
                    .foregroundColor(labelColor)
            } else {
                Text(primaryLabel)
                    .font(font)
                    .foregroundColor(labelColor)
                    // Multi-character labels ("123") outgrow the cell before
                    // the size cap does; shrink instead of wrapping.
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
    }

    // MARK: - Hint Overlay

    /// Mapping from swipe `GestureType` to the SwiftUI `Alignment` where
    /// the hint label should be placed. These are PHYSICAL edges: the render
    /// tree is pinned to `.leftToRight` (see `keyContent`) so `.leading`
    /// resolves to the physical left and `.trailing` to the physical right
    /// regardless of the system language. Must never be mirrored for RTL —
    /// the swipe gesture classification is physical, so mirroring the hints
    /// would show a glyph on the opposite edge from the swipe that produces
    /// it. `internal` (not `private`) so the guard tests can lock the mapping.
    static let hintAlignments: [GestureType: Alignment] = [
        .swipeUp: .top,
        .swipeDown: .bottom,
        .swipeLeft: .leading,
        .swipeRight: .trailing,
        .swipeUpLeft: .topLeading,
        .swipeUpRight: .topTrailing,
        .swipeDownLeft: .bottomLeading,
        .swipeDownRight: .bottomTrailing,
    ]

    /// The gestures `hintOverlay` draws, in a fixed order. A static list keeps
    /// the hint layer order stable across launches (dictionary iteration order
    /// is seeded per process) and allocates nothing per render; gestures a key
    /// does not bind drop out via the `key.bindings[gesture]` lookup. Must
    /// cover exactly `hintAlignments` — a missing entry silently hides that
    /// hint. `internal` (not `private`) so the guard test can lock it.
    static let hintGestureOrder: [GestureType] = GestureType.allCases.filter(\.isSwipe)

    /// Maps certain key actions to SF Symbol names for hint rendering.
    private static func hintIcon(for action: KeyAction) -> String? {
        switch action {
        case .advanceToNextInputMode: "globe"
        case .dismissKeyboard: "keyboard.chevron.compact.down"
        case .copy: "doc.on.doc"
        case .paste: "doc.on.clipboard"
        case .cut: "scissors"
        // Note: on the globe key `hintOverlay` renders the current-language
        // label (e.g. "DE") for this action instead — both occupy the same
        // directional slot, so the more informative label wins there. The
        // icon keeps the action→icon mapping complete for any other render
        // of a language-switch binding.
        case .switchToNextLanguage: "globe.badge.chevron.backward"
        default: nil
        }
    }

    /// Directional edge padding for hint labels. Padding is only applied on
    /// the edges where the hint is aligned, keeping hints close to the key
    /// border and away from the center label. The `leading`/`trailing` insets
    /// resolve to physical left/right because the render tree is pinned to
    /// `.leftToRight`; like `hintAlignments`, this table must not be mirrored
    /// for RTL. `internal` (not `private`) so the guard tests can lock it.
    static func hintEdgePadding(
        for gesture: GestureType, horizontal: CGFloat, vertical: CGFloat
    ) -> EdgeInsets {
        switch gesture {
        case .swipeUp:
            EdgeInsets(top: vertical, leading: 0, bottom: 0, trailing: 0)
        case .swipeDown:
            EdgeInsets(top: 0, leading: 0, bottom: vertical, trailing: 0)
        case .swipeLeft:
            EdgeInsets(top: 0, leading: horizontal, bottom: 0, trailing: 0)
        case .swipeRight:
            EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: horizontal)
        case .swipeUpLeft:
            EdgeInsets(top: vertical, leading: horizontal, bottom: 0, trailing: 0)
        case .swipeUpRight:
            EdgeInsets(top: vertical, leading: 0, bottom: 0, trailing: horizontal)
        case .swipeDownLeft:
            EdgeInsets(top: 0, leading: horizontal, bottom: vertical, trailing: 0)
        case .swipeDownRight:
            EdgeInsets(top: 0, leading: 0, bottom: vertical, trailing: horizontal)
        default:
            EdgeInsets()
        }
    }

    private var hintOverlay: some View {
        // Scale padding proportionally with font size
        let fontRatio = scaledHintFontSize / KeyboardConstants.FontSizes.hintReferenceFontSize
        let hPad = KeyboardConstants.FontSizes.hintBaseHorizontalPadding * fontRatio
        let vPad = KeyboardConstants.FontSizes.hintBaseVerticalPadding * fontRatio

        // Each hint fills the cell via an infinity frame and pins to its
        // directional alignment, so the overlay needs no size measurement —
        // and the key no extra layout container.
        return ZStack {
            ForEach(Self.hintGestureOrder, id: \.self) { gesture in
                if let binding = key.bindings[gesture],
                   let alignment = Self.hintAlignments[gesture] {
                    if binding.action == .switchToNextLanguage {
                        if isLanguageLabelShown {
                            Text(languageLabel)
                                .font(.system(size: scaledHintFontSize * 0.75, weight: .semibold, design: .rounded))
                                .foregroundStyle(theme.hintIconProminent)
                                .fixedSize()
                                .padding(Self.hintEdgePadding(for: gesture, horizontal: hPad, vertical: vPad))
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
                        }
                    } else if Self.hasHintContent(binding), isLabelVisible(binding) {
                        Self.hintContent(for: binding, fontSize: scaledHintFontSize, theme: theme)
                            .fixedSize()
                            .padding(Self.hintEdgePadding(for: gesture, horizontal: hPad, vertical: vPad))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Whether a binding has anything to draw as a hint: a text label, or an
    /// action that maps to an icon (globe, dismiss, copy/cut/paste). Utility
    /// icon hints carry an empty label on purpose — their glyph is derived
    /// from the action, so gating on the label alone would hide them entirely.
    static func hasHintContent(_ binding: KeyBinding) -> Bool {
        !binding.label.isEmpty || hintIcon(for: binding.action) != nil
    }

    /// Whether the icon is a "globe-style" hint (globe, dismiss) that gets
    /// larger, bolder styling vs. a "symbols-style" hint (copy, paste, cut).
    private static func isGlobeStyleIcon(for action: KeyAction) -> Bool {
        switch action {
        case .advanceToNextInputMode, .dismissKeyboard: true
        default: false
        }
    }

    /// One hint glyph in the theme color of its kind. Static so that
    /// `ThemeMiniature` draws its hints through the same mapping of binding to
    /// color role instead of a copy that could drift.
    @ViewBuilder
    static func hintContent(for binding: KeyBinding, fontSize: CGFloat, theme: ResolvedTheme) -> some View {
        if let iconName = hintIcon(for: binding.action) {
            if isGlobeStyleIcon(for: binding.action) {
                // Globe / dismiss: larger, bolder for discoverability
                Image(systemName: iconName)
                    .font(.system(size: fontSize * 0.75, weight: .medium))
                    .foregroundStyle(theme.hintIconProminent)
            } else {
                // Copy / paste / cut: smaller, lighter to avoid visual clutter
                Image(systemName: iconName)
                    .font(.system(size: fontSize * 0.6, weight: .regular))
                    .foregroundStyle(theme.hintIconSubtle)
            }
        } else {
            // Text hint — letters get higher prominence than symbols
            let isLetter = binding.label.first?.isLetter ?? false
            Text(binding.label)
                .font(.system(
                    size: fontSize,
                    weight: isLetter ? .medium : .regular,
                    design: .rounded
                ))
                .foregroundStyle(isLetter ? theme.hintLetter : theme.hintSymbol)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
    }
}

/// A cell's touch target: the cell, grown on each side where the key is drawn
/// beyond it.
private struct TouchTarget: Shape {
    let keyInsets: EdgeInsets

    func path(in rect: CGRect) -> Path {
        let left = min(keyInsets.leading, 0)
        let top = min(keyInsets.top, 0)
        return Path(CGRect(
            x: rect.minX + left,
            y: rect.minY + top,
            width: rect.width - left - min(keyInsets.trailing, 0),
            height: rect.height - top - min(keyInsets.bottom, 0)
        ))
    }
}
