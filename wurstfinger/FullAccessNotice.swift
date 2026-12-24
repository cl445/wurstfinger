//
//  FullAccessNotice.swift
//  wurstfinger
//
//  Tells the user what the app knows about the keyboard's Full Access.
//

import SwiftUI

/// The keyboard's Full Access as far as its reports in the app group allow a
/// conclusion (see `FullAccessStatus`).
@propertyWrapper
struct ReportedFullAccess: DynamicProperty {
    @AppStorage(SettingsKey.keyboardFullAccess.rawValue, store: SharedDefaults.store)
    private var wasGranted = false

    @AppStorage(SettingsKey.keyboardFullAccessConfirmedAt.rawValue, store: SharedDefaults.store)
    private var confirmedAt = 0.0

    var wrappedValue: FullAccessStatus {
        FullAccessStatus(wasGranted: wasGranted, confirmedAt: confirmedAt)
    }
}

/// Explains that haptic feedback needs Full Access and where to enable it.
///
/// The way to enable it is shown in every state: a revocation is never
/// reported, so even a recent confirmation can be out of date. Only the
/// "probably off" state is styled as a warning.
struct HapticFullAccessNotice: View {
    let status: FullAccessStatus

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 6) {
                switch status {
                case .confirmed:
                    EmptyView()
                case .unconfirmed:
                    Text(
                        "Full Access has not been confirmed for a while. Open the keyboard once; if this notice stays, Full Access is probably off."
                    )
                case .probablyOff:
                    Text("Full Access is probably off. If you have turned it on, open the keyboard once and this notice disappears.")
                }
                Text(
                    "Haptic feedback requires Full Access. Enable it in **Settings › Wurstfinger › Keyboards › Wurstfinger › Allow Full Access**."
                )
            }
            .font(.caption)
            .foregroundColor(status == .probablyOff ? .primary : .secondary)
            .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: status == .probablyOff ? "exclamationmark.triangle.fill" : "info.circle")
                .foregroundColor(status == .probablyOff ? .orange : .secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
