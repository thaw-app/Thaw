//
//  NewFeatures.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Which settings carry a New tag, and which pages do in the sidebar. The tags leave with the next minor release.
enum NewFeatures {
    nonisolated static let areTagged = WhatsNewAnnouncement.covers(Constants.versionString)

    /// Pages with a new setting on them. Simple Mode leaves out the new rows of the other pages.
    static func pages(simpleMode: Bool) -> Set<SettingsNavigationIdentifier> {
        simpleMode ? [.menuBarAppearance, .thawBar] : [.menuBarLayout, .visibility, .menuBarAppearance, .thawBar]
    }

    /// Pages whose sidebar row is still tagged: those with something new that haven't been opened since the update.
    static func unseenPages(simpleMode: Bool, version: String = Constants.versionString) -> Set<SettingsNavigationIdentifier> {
        guard WhatsNewAnnouncement.covers(version) else { return [] }
        let seen = Set(Defaults.stringArray(forKey: .seenNewFeaturePages) ?? [])
        return pages(simpleMode: simpleMode).filter { !seen.contains(seenName(of: $0)) }
    }

    private static func markSeen(_ page: SettingsNavigationIdentifier, simpleMode: Bool, version: String = Constants.versionString) {
        guard unseenPages(simpleMode: simpleMode, version: version).contains(page) else { return }
        let seen = Defaults.stringArray(forKey: .seenNewFeaturePages) ?? []
        Defaults.set(seen + [seenName(of: page)], forKey: .seenNewFeaturePages)
    }

    /// Marks the open page as seen and returns the pages still tagged.
    static func opened(_ page: SettingsNavigationIdentifier, simpleMode: Bool, version: String = Constants.versionString) -> Set<SettingsNavigationIdentifier> {
        markSeen(page, simpleMode: simpleMode, version: version)
        return unseenPages(simpleMode: simpleMode, version: version)
    }

    /// Named with the release, so the next one's pages start unseen.
    private static func seenName(of page: SettingsNavigationIdentifier) -> String {
        "\(WhatsNewAnnouncement.release)/\(page.rawValue)"
    }

    /// The tag as text, for the sidebar, which takes a page's name as one Text.
    static func tagged(_ title: Text) -> Text {
        let tag = Text("New", comment: "A tag beside a setting or page that the latest release added.")
        var parts = LocalizedStringKey.StringInterpolation(literalCapacity: 2, interpolationCount: 3)
        parts.appendInterpolation(title)
        parts.appendLiteral("  ")
        parts.appendInterpolation(Text(Image(systemName: "sparkles")).foregroundStyle(ThawInk.supporting))
        parts.appendLiteral(" ")
        parts.appendInterpolation(tag.foregroundStyle(ThawInk.supporting))
        return Text(LocalizedStringKey(stringInterpolation: parts))
    }
}

/// A setting's name with a New tag beside it while its release is the latest one.
struct NewFeatureLabel: View {
    let title: LocalizedStringResource

    init(_ title: LocalizedStringResource) {
        self.title = title
    }

    var body: some View {
        HStack(spacing: ThawSpacing.compact) {
            Text(title)
            if NewFeatures.areTagged {
                NewFeatureTag()
            }
        }
    }
}

private struct NewFeatureTag: View {
    @Environment(\.self) private var environment

    var body: some View {
        HStack(spacing: ThawSpacing.hairline) {
            Image(systemName: "sparkles")
                .accessibilityHidden(true)
            Text("New", comment: "A tag beside a setting or page that the latest release added.")
        }
        .font(ThawType.caption.weight(.medium))
        .foregroundStyle(ThawAccentInk.color(on: .accentColor, in: environment))
        .padding(.horizontal, ThawSpacing.compact)
        .padding(.vertical, ThawSpacing.hairline)
        .background(Color.accentColor, in: Capsule(style: .continuous))
        .fixedSize()
    }
}
