//
//  ThemeRenderingTests.swift
//  WurstfingerTests
//
//  Pins the wiring between a theme and the pixels the keyboard draws.
//

import SwiftUI
import Testing
import UIKit
@testable import WurstfingerApp

@MainActor
@Suite(.serialized)
struct ThemeRenderingTests {
    /// The resolved theme has to reach the keys through the environment.
    /// Without the injection every key silently renders Classic.
    @Test func theKeysRenderTheThemeTheRootResolved() throws {
        var theme = BuiltInThemes.classic
        theme.boardColor = .fixed(hex: "#0000FF")
        theme.keyColor = .fixed(hex: "#FF0000")
        let image = try snapshot(DataDrivenKeyboardRootView(
            viewModel: makeViewModel(),
            overrideWidth: Self.size.width,
            themeOverride: theme
        ))
        #expect(image.fraction { $0.red > 200 && $0.blue < 60 } > 0.3)
    }

    /// The utility column and the space bar paint their own colors, the letter
    /// keys keep theirs.
    @Test func utilityKeysPaintTheirOwnColors() throws {
        var theme = BuiltInThemes.classic
        theme.boardColor = .fixed(hex: "#0000FF")
        theme.keyColor = .fixed(hex: "#FF0000")
        theme.utilityKeyColor = .fixed(hex: "#00FF00")
        theme.utilityKeyColorAlternate = .fixed(hex: "#FF00FF")
        let image = try snapshot(DataDrivenKeyboardRootView(
            viewModel: makeViewModel(),
            overrideWidth: Self.size.width,
            themeOverride: theme
        ))
        #expect(image.fraction { $0.red > 200 && $0.green < 60 && $0.blue < 60 } > 0.15)
        #expect(image.fraction { $0.green > 200 && $0.red < 60 } > 0.1)
        #expect(image.fraction { $0.red > 200 && $0.green < 60 && $0.blue > 200 } > 0.03)
    }

    /// The theme's spacing decides how much of the board shows between the keys.
    @Test func theThemeSetsTheGapBetweenTheKeys() throws {
        func boardFraction(spacing: Double) throws -> Double {
            var theme = BuiltInThemes.classic
            theme.boardColor = .fixed(hex: "#0000FF")
            theme.keyColor = .fixed(hex: "#FF0000")
            theme.cornerRadius = 0
            theme.keySpacing = spacing
            return try Double(snapshot(DataDrivenKeyboardRootView(
                viewModel: makeViewModel(),
                overrideWidth: Self.size.width,
                themeOverride: theme
            )).fraction { $0.blue > 200 && $0.red < 60 && $0.green < 60 })
        }
        let (none, normal, wide) = try (boardFraction(spacing: 0), boardFraction(spacing: 5), boardFraction(spacing: 9))
        #expect(none < normal)
        #expect(normal < wide)
    }

    /// Native glass is applied to the label, and the space bar's label is
    /// empty: without a frame of its own the pane has no size and the key is
    /// invisible while still taking touches.
    @Test func aGlassSpaceBarFillsItsCell() throws {
        guard #available(iOS 26.0, *) else { return }
        let viewModel = makeViewModel()
        let mode = try #require(viewModel.activeModeFromDefinition)
        let space = try #require(mode.keys[UtilitySlot.space])
        let image = try snapshot(
            ZStack {
                // Past the safe area too, or the bare window counts as key.
                Color.black.ignoresSafeArea()
                KeyView(key: space, onGesture: { _, _, _ in }, onTouchDown: {}, settings: .stock, metrics: .reference)
                    .frame(width: 200, height: 60)
            }
            .environment(\.keyboardTheme, BuiltInThemes.liquidGlass.resolved())
        )
        #expect(image.fraction { $0.red > 8 } > 0.05)
    }

    /// A glass board is painted where it is needed for touches, between the
    /// keys, and nowhere else: a fill reaching the keyboard's edges ends in a
    /// visible step against the system's globe and dictation strip.
    @Test func aGlassBoardFillsOnlyTheGapsBetweenTheKeys() throws {
        var theme = BuiltInThemes.classic
        theme.boardSurface = .glass
        theme.keyColor = .fixed(hex: "#FF0000")
        let image = try snapshot(
            ZStack {
                Color.white.ignoresSafeArea()
                DataDrivenKeyboardRootView(
                    viewModel: makeViewModel(),
                    overrideWidth: Self.size.width,
                    themeOverride: theme
                )
            }
            // Dark, so the nearly clear fill is black and shows on white.
            .environment(\.colorScheme, .dark)
        )
        let isFill = { (pixel: PixelBuffer.Pixel) in
            pixel.green == pixel.red && pixel.green == pixel.blue && (245 ... 252).contains(pixel.green)
        }
        #expect(image.fraction(where: isFill) > 0.02)
        let margin = 0 ..< Int(KeyboardConstants.Layout.horizontalPadding) - 1
        #expect(image.fraction(inColumns: margin) { $0.red == 255 && $0.green == 255 && $0.blue == 255 } == 1)
    }

    /// The appearance being edited decides what a glass board shows in the
    /// preview, not the appearance of the device the editor runs on.
    @Test(arguments: [ColorScheme.light, .dark])
    func thePreviewBackdropFollowsTheEditedAppearance(edited: ColorScheme) throws {
        var theme = BuiltInThemes.classic
        theme.boardSurface = .glass
        theme.keyColor = .fixed(hex: "#FF0000")
        let image = try snapshot(
            ZStack {
                (edited == .dark ? Color.white : .black).ignoresSafeArea()
                InteractiveKeyboardPreview(
                    width: .constant(200),
                    appearanceOverride: edited,
                    themeOverride: theme,
                    compactHeight: Self.size.height
                )
            }
            .environment(\.colorScheme, edited == .dark ? .light : .dark)
        )
        // Neither the keys nor the plain page behind the preview.
        let isBackdrop = { (pixel: PixelBuffer.Pixel) in
            let isGray = abs(Int(pixel.red) - Int(pixel.green)) < 8 && abs(Int(pixel.green) - Int(pixel.blue)) < 12
            return isGray && (edited == .dark ? 20 ... 80 : 200 ... 245).contains(pixel.green)
        }
        #expect(image.fraction(where: isBackdrop) > 0.15)
    }

    // MARK: - Helpers

    private static let size = CGSize(width: 360, height: 300)

    private func makeViewModel() -> KeyboardViewModel {
        let viewModel = KeyboardViewModel(userDefaults: InMemoryUserDefaults(), shouldPersistSettings: false)
        viewModel.loadDefinition(for: "de_DE")
        return viewModel
    }

    private func snapshot(_ view: some View) throws -> PixelBuffer {
        // Without a scene the window is never composited and draws black.
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: Self.size)
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: Self.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        return try PixelBuffer(#require(image.cgImage))
    }
}

private struct PixelBuffer {
    typealias Pixel = (red: UInt8, green: UInt8, blue: UInt8)

    private var bytes: [UInt8]
    private let width: Int

    init(_ image: CGImage) throws {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(
                data: buffer.baseAddress,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: image.width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        self.bytes = bytes
        width = image.width
    }

    /// Share of pixels that satisfy `matches`, optionally in some columns only.
    func fraction(inColumns columns: Range<Int>? = nil, where matches: (Pixel) -> Bool) -> Double {
        let pixels = stride(from: 0, to: bytes.count, by: 4).filter { offset in
            columns?.contains(offset / 4 % width) ?? true
        }
        let count = pixels.count { matches((bytes[$0], bytes[$0 + 1], bytes[$0 + 2])) }
        return Double(count) / Double(pixels.count)
    }
}
