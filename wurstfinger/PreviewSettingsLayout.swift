//
//  PreviewSettingsLayout.swift
//  wurstfinger
//
//  Shared layout of the settings screens that pin a live keyboard preview.
//

import SwiftUI

/// Pins a keyboard preview next to the controls that change it: above them in
/// portrait, beside them where the height is compact (iPhone in landscape),
/// because there the preview alone would use up the whole screen.
///
/// `controls` must bring its own scrolling (a `ScrollView` or `Form`). The
/// preview stays *outside* of it, so its typing gestures never compete with the
/// scroll gesture.
struct PreviewSettingsLayout<Preview: View, Controls: View>: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var spacing: CGFloat = 20
    var verticalPadding: CGFloat = 20
    @ViewBuilder let preview: Preview
    @ViewBuilder let controls: Controls

    /// Height the controls keep in portrait however large the keyboard is:
    /// enough for one slider with its heading, so that a keyboard set too
    /// large can be made smaller again on a small iPhone.
    private static var minControlsHeight: CGFloat {
        120
    }

    /// `AnyLayout` keeps the identity of both children across a rotation, so
    /// text typed into the preview and the scroll position survive it.
    private var layout: AnyLayout {
        verticalSizeClass == .compact
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 0))
            : AnyLayout(VStackLayout(spacing: spacing))
    }

    var body: some View {
        layout {
            preview
                .padding(.horizontal, 16)
                .layoutPriority(verticalSizeClass == .compact ? 0 : 1)
            controls
                .frame(maxWidth: .infinity, minHeight: Self.minControlsHeight)
        }
        .padding(.vertical, verticalSizeClass == .compact ? 8 : verticalPadding)
    }
}
