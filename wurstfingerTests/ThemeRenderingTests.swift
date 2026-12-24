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

    // MARK: - Helpers

    private static let size = CGSize(width: 360, height: 300)

    private func makeViewModel() -> KeyboardViewModel {
        let viewModel = KeyboardViewModel(shouldPersistSettings: false)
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
    private var bytes: [UInt8]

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
    }

    /// Share of pixels that satisfy `matches`.
    func fraction(where matches: ((red: UInt8, green: UInt8, blue: UInt8)) -> Bool) -> Double {
        let pixels = stride(from: 0, to: bytes.count, by: 4)
        let count = pixels.count { matches((bytes[$0], bytes[$0 + 1], bytes[$0 + 2])) }
        return Double(count) / Double(bytes.count / 4)
    }
}
