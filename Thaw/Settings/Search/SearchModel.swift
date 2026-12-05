//
//  SearchModel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Ifrit
import SwiftUI

// MARK: - SearchGroup

/// A group of search results that belong to the same settings pane.
struct SearchGroup: Identifiable {
    let pane: SettingsNavigationIdentifier
    let entries: [SearchEntry]

    var id: String {
        pane.rawValue
    }
}

// MARK: - SearchItem

/// A precomputed searchable wrapper around a SearchEntry.
///
/// The properties are built once at initialization rather than re-derived
/// on every fuzzy search, so the static corpus is tokenized a single time.
private struct SearchItem: Searchable {
    let entry: SearchEntry
    let properties: [FuseProp]

    init(entry: SearchEntry) {
        self.entry = entry
        // Weight the title highest, then keywords, then the description.
        // Lower weight values contribute less to the diff score, so a
        // match in the title ranks above a match in the description.
        let weights = SearchWeights.settings
        var props = [FuseProp(entry.titleText, weight: weights.title)]
        if !entry.keywords.isEmpty {
            props.append(FuseProp(entry.keywords.joined(separator: " "), weight: weights.keywords))
        }
        if let descriptionText = entry.descriptionText {
            props.append(FuseProp(descriptionText, weight: weights.description))
        }
        self.properties = props
    }
}

// MARK: - SearchModel

/// The model behind the settings sidebar search.
///
/// Uses Fuse to fuzzy-match the static SearchIndex, then groups
/// the ranked results by pane into SearchGroups for
/// SearchResultsList.
@MainActor
@Observable
final class SearchModel {
    var searchText = "" {
        didSet {
            updateDisplayedItems()
        }
    }

    var displayedGroups = [SearchGroup]()

    /// Pages whose module is off. The sidebar leaves them out, so search does too.
    var turnedOffPanes: Set<SettingsNavigationIdentifier> = [] {
        didSet {
            guard oldValue != turnedOffPanes else { return }
            updateDisplayedItems()
        }
    }

    /// Simple Mode hides rows on the pages it keeps, so search leaves those out too.
    var isSimpleMode = false {
        didSet {
            guard oldValue != isSimpleMode else { return }
            updateDisplayedItems()
        }
    }

    @ObservationIgnored
    let fuse = Fuse(threshold: 0.5)

    /// The static search corpus, tokenized once and reused across queries.
    @ObservationIgnored
    private let searchItems = SearchIndex.entries.map(SearchItem.init)

    /// Rebuilds displayedGroups from the current searchText.
    func updateDisplayedItems() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            // The view renders the normal pane list when the query is empty, so
            // the model only ever owns filtered results.
            displayedGroups = []
            return
        }

        let fuseResults = fuse.searchSync(query, in: searchItems, by: \.properties)

        // A row that exists only with diagnostic logging on isn't offered while it is off.
        let showsLogSettings = Defaults.bool(forKey: .enableDiagnosticLogging)
        let scored = fuseResults.compactMap { result -> (item: SearchItem, diffScore: Double)? in
            let item = searchItems[result.index]
            guard showsLogSettings || !item.entry.needsDiagnosticLogging else { return nil }
            guard !turnedOffPanes.contains(item.entry.pane) else { return nil }
            guard !isSimpleMode || !item.entry.isFullModeOnly else { return nil }
            return (item: item, diffScore: result.diffScore)
        }

        // Rank globally by relevance, then group by pane preserving the rank
        // order within each pane. Pane order follows the best-scoring entry.
        let ranked = SearchRanker.sortedByRelevance(scored)

        var grouped: [SettingsNavigationIdentifier: [SearchEntry]] = [:]
        var paneOrder: [SettingsNavigationIdentifier] = []
        for item in ranked {
            let pane = item.entry.pane
            if grouped[pane] == nil {
                paneOrder.append(pane)
            }
            grouped[pane, default: []].append(item.entry)
        }

        displayedGroups = paneOrder.map { pane in
            SearchGroup(pane: pane, entries: grouped[pane] ?? [])
        }
    }
}
