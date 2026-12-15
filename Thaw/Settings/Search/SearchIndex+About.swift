//
//  SearchIndex+About.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

nonisolated extension SearchIndex {
    // MARK: About Settings

    static let aboutEntries: [SearchEntry] = [
        SearchEntry(
            id: "about.updateChannel",
            title: "Update channel",
            descriptionText: String(localized: "Choose Beta or Alpha updates. Automatic updates can be Off, Check only, or Check and download."),
            pane: .about,
            section: "Updates",
            keywords: ["update", "channel", "beta", "alpha", "nightly", "automatic", "check", "download"],
            property: nil
        ),
        SearchEntry(
            id: "about.replayOnboarding",
            title: "Show welcome screens again",
            descriptionText: String(localized: "Review the feature tour and permission setup again. It's in the … menu on the About page."),
            pane: .about,
            keywords: ["onboarding", "replay", "tour", "welcome", "setup", "permissions", "intro"],
            property: nil
        ),
    ]
}
