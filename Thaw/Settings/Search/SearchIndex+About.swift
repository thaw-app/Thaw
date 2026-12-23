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
            keywords: String(
                localized: "update, channel, beta, alpha, nightly, automatic, check, download",
                comment: "Words that find the Update channel setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "about.replayOnboarding",
            title: "Show welcome screens again",
            descriptionText: String(localized: "Review the feature tour and permission setup again. It's in the … menu on the About page."),
            pane: .about,
            keywords: String(
                localized: "onboarding, replay, tour, welcome, setup, permissions, intro",
                comment: "Words that find the Show welcome screens again setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
    ]
}
