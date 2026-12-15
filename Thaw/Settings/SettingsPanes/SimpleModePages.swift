//
//  SimpleModePages.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension EnvironmentValues {
    /// The page whose rows a Simple Mode page shows in its own form. Nil on a page of its own.
    @Entry var settingsPagePart: SettingsPagePart?
}

/// A page shown inside a Simple Mode page, and whether a heading names it there.
struct SettingsPagePart {
    let pane: SettingsNavigationIdentifier
    let showsHeading: Bool
}

/// A Simple Mode page that shows its own rows, then those of each page it takes under that page's heading.
struct SimpleModePage<Part: View>: View {
    let page: SettingsNavigationIdentifier
    @ViewBuilder let part: (SettingsNavigationIdentifier) -> Part

    var body: some View {
        ThawForm {
            ForEach(SettingsSidebarPanes.simpleModeParts(of: page), id: \.self) { pane in
                part(pane)
                    .environment(\.settingsPagePart, SettingsPagePart(pane: pane, showsHeading: pane != page))
            }
        }
        .sliderLabelAlignment()
    }
}

/// A page's form, or its rows inside a Simple Mode page. Chrome (alerts, dialogs, tasks) wraps the
/// form, or inside a Simple Mode page the page's heading. The host page's own rows have no heading,
/// so their chrome is dropped.
struct SettingsPageForm<Content: View, Decorated: View>: View {
    @Environment(\.settingsPagePart) private var part
    private let content: Content
    private let chrome: (SettingsPageBase<Content>) -> Decorated

    init(@ViewBuilder content: () -> Content, chrome: @escaping (SettingsPageBase<Content>) -> Decorated) {
        self.content = content()
        self.chrome = chrome
    }

    var body: some View {
        if let part {
            if part.showsHeading {
                // A footer: a row would draw an empty card, and the grouped form greys the header after a header-only section.
                ThawSection {
                    EmptyView()
                } footer: {
                    chrome(SettingsPageBase(content: nil, heading: part.pane))
                }
            }
            content
        } else {
            chrome(SettingsPageBase(content: content, heading: nil))
        }
    }
}

extension SettingsPageForm where Decorated == SettingsPageBase<Content> {
    init(@ViewBuilder content: () -> Content) {
        self.init(content: content) { $0 }
    }
}

/// A page's form on its own, or, inside a Simple Mode page, the anchor that opening the page scrolls to. The anchor has
/// no text, as on a page of its own, where the window's title names the page; VoiceOver still reads it as a heading.
struct SettingsPageBase<Content: View>: View {
    let content: Content?
    let heading: SettingsNavigationIdentifier?

    var body: some View {
        if let content {
            ThawForm { content }
        } else if let heading {
            Color.clear
                .frame(height: 0)
                .accessibilityElement()
                .accessibilityLabel(Text(heading.localized))
                .accessibilityAddTraits(.isHeader)
                .id(SettingsSidebarPanes.simpleModeAnchor(of: heading))
        }
    }
}
