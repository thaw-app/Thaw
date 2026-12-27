//
//  SearchModel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Ifrit
import SwiftUI
import ThawUI

// MARK: - SearchGroup

/// A group of search results that belong to the same settings pane.
typealias SearchGroup = SettingsSearchGroup<SettingsNavigationIdentifier, SearchEntry>

// MARK: - SearchItem

/// A precomputed searchable wrapper around a SearchEntry.
///
/// The properties are built once at initialization rather than re-derived
/// on every fuzzy search, so the static corpus is tokenized a single time.
private struct SearchItem: Searchable {
    let entry: SearchEntry
    let properties: [FuseProp]

    init(entry: SearchEntry, locale: Locale) {
        self.entry = entry
        // Weight the title highest, then keywords, then the description.
        // Lower weight values contribute less to the diff score, so a
        // match in the title ranks above a match in the description.
        let weights = SearchWeights.settings
        let title = entry.localizedTitle(in: locale)
        var props = [FuseProp(title, weight: weights.title)]
        if entry.titleText != title {
            props.append(FuseProp(entry.titleText, weight: weights.title))
        }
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
/// Uses Fuse to fuzzy-match the static SearchIndex; the shared model
/// ranks the results and groups them by pane into SearchGroups for
/// SearchResultsList.
@MainActor
@Observable
final class SearchModel {
    var searchText: String {
        get { model.searchText }
        set { model.searchText = newValue }
    }

    var displayedGroups: [SearchGroup] {
        model.displayedGroups
    }

    /// Pages whose module is off. The sidebar leaves them out, so search does too.
    var turnedOffPanes: Set<SettingsNavigationIdentifier> = [] {
        didSet {
            guard oldValue != turnedOffPanes else { return }
            updateDisplayedItems()
        }
    }

    /// Turned-off pages that one result offers to turn on when the query matches a row of theirs.
    var offeredPanes: Set<SettingsNavigationIdentifier> = [] {
        didSet {
            guard oldValue != offeredPanes else { return }
            updateDisplayedItems()
        }
    }

    /// Simple Mode hides rows on the pages it keeps, so search leaves those out too. It has no
    /// search field either, so a query typed in the full settings ends with the switch.
    var isSimpleMode = false {
        didSet {
            guard oldValue != isSimpleMode else { return }
            if isSimpleMode {
                searchText = ""
            }
            updateDisplayedItems()
        }
    }

    /// Whether the Hiding method row is on the page to be found.
    @ObservationIgnored
    var isFullHidingAvailable = HidingMethod.isFullAvailable

    @ObservationIgnored
    let fuse = Fuse(threshold: 0.5)

    /// The static search corpus, tokenized once and reused across queries.
    @ObservationIgnored
    private let searchItems: [SearchItem]

    /// In Simple Mode, a result on a folded page is grouped under the page that shows it, where it opens.
    @ObservationIgnored
    private lazy var model = SettingsSearchModel<SettingsNavigationIdentifier, SearchEntry>(
        entries: [],
        pane: { [unowned self] entry in
            isSimpleMode ? SettingsSidebarPanes.simpleModeFolds[entry.pane] ?? entry.pane : entry.pane
        },
        score: { [unowned self] query, _ in scored(query) }
    )

    init(locale: Locale = .current) {
        searchItems = SearchIndex.entries.map { SearchItem(entry: $0, locale: locale) }
    }

    /// Rebuilds displayedGroups from the current searchText.
    func updateDisplayedItems() {
        model.updateDisplayedItems()
    }

    private func scored(_ query: String) -> [(item: SearchEntry, diffScore: Double)] {
        let fuseResults = fuse.searchSync(query, in: searchItems, by: \.properties)

        // A row that exists only with diagnostic logging on isn't offered while it is off,
        // nor one that exists only where Built-in display only or the Full hiding method is offered.
        let showsLogSettings = Defaults.bool(forKey: .enableDiagnosticLogging)
        let offersBuiltInDisplayOnly = NSScreen.offersBuiltInDisplayOnly(isOn: Defaults.bool(forKey: .showLookOnBuiltInDisplayOnly))
        let matches = fuseResults.compactMap { result -> (item: SearchEntry, diffScore: Double)? in
            let item = searchItems[result.index]
            guard showsLogSettings || !item.entry.needsDiagnosticLogging else { return nil }
            guard offersBuiltInDisplayOnly || !item.entry.needsBuiltInDisplayOffer else { return nil }
            guard isFullHidingAvailable || !item.entry.needsFullHiding else { return nil }
            guard !isSimpleMode || !SearchIndex.fullModeOnlyIDs.contains(item.entry.id) else { return nil }
            return (item: item.entry, diffScore: result.diffScore)
        }
        // A page that is off shows none of its rows, only the offer to turn it on, which Simple Mode leaves out with the modules.
        let shown = matches.filter { !turnedOffPanes.contains($0.item.pane) }
        return shown + ModuleOffer.entries(for: matches, offered: isSimpleMode ? [] : offeredPanes.intersection(turnedOffPanes))
    }
}
