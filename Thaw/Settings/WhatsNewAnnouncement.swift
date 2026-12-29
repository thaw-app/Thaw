//
//  WhatsNewAnnouncement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Above a 3.1 release's notes in What's New: what 3.1 brings, with the right-click choice, a way into
/// Simple Mode and the website's page on what Thaw can access. Drawn like the notes' own callouts, on the accent's glass.
struct WhatsNewAnnouncement: View {
    /// The releases whose notes the card sits above.
    nonisolated static let release = "3.1"

    let general: GeneralSettings
    let openSettings: () -> Void
    @Environment(\.openURL) private var openURL

    nonisolated static func covers(_ version: String) -> Bool {
        version.hasPrefix(release + ".")
    }

    private var settingsTitle: LocalizedStringResource {
        general.simpleMode ? "Open Settings" : "Try Simple Mode"
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.row) {
            Label {
                Text("New features and a redesigned Simple Mode")
                    .font(ReadingPageType.body.weight(.semibold))
            } icon: {
                Image(systemName: "megaphone")
            }
            .foregroundStyle(.tint)
            .accessibilityAddTraits(.isHeader)

            ReadingParagraph(AttributedString(localized: "A right click on the \(Constants.displayName) icon can open a pane with your menu bar's apps, under the icon or as a sidebar. Simple Mode now uses the settings window's sidebar, with fewer pages and options."))

            HStack(spacing: ThawSpacing.gutter) {
                ThawIconRightClickPicker(general: general)
                    .fixedSize()
                Spacer(minLength: 0)
                Button(settingsTitle) {
                    general.simpleMode = true
                    openSettings()
                }
                .buttonStyle(.settingsGlass)
            }

            Divider()

            HStack(spacing: ThawSpacing.gutter) {
                ReadingParagraph(AttributedString(localized: "Our website now lists what \(Constants.displayName) reads, what it changes and when it goes online."))
                Spacer(minLength: 0)
                Button("See what \(Constants.displayName) can access") {
                    openURL(Constants.trustURL)
                }
                .buttonStyle(.settingsGlass)
                .fixedSize()
            }
        }
        .padding(ThawSpacing.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Color.clear
                .thawGlass(.accent(.accentColor), in: shape)
        }
    }
}
