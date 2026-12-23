//
//  SettingsSearchResults.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Search results in the detail column, on the same reading width as the
/// panes they stand in for.
struct SettingsSearchResults: View {
    @Environment(AppState.self) private var appState
    @Environment(SearchModel.self) private var searchModel
    let navigationState: AppNavigationState

    private var resultCount: Int {
        searchModel.displayedGroups.reduce(0) { $0 + $1.entries.count }
    }

    var body: some View {
        @Bindable var searchModel = searchModel
        if searchModel.displayedGroups.isEmpty {
            SearchEmptyView(query: searchModel.searchText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                // A count makes a long list read as bounded, and tells the
                // reader whether narrowing the query is worth it.
                SettingsSearchResultCount(Text("^[\(resultCount) result](inflect: true)")).rollingNumber(resultCount)
                    .padding(.horizontal, SettingsDetailLayout.titleHorizontalInset + 6)
                    .padding(.bottom, ThawSpacing.compact)

                SearchResultsList(groups: searchModel.displayedGroups) { entry in
                    if let pane = ModuleOffer.pane(of: entry) {
                        ModuleOffer.turnOn(pane, moduleHost: appState.moduleHost, profiles: appState.profilesFeature)
                        SettingsSidebarPanes.open(pane, searchModel: searchModel, navigationState: navigationState)
                    } else {
                        SettingsSearchNavigation.openSearchResult(
                            entry,
                            state: SettingsSearchState(appState: appState),
                            navigationState: navigationState,
                            query: &searchModel.searchText
                        )
                    }
                }
                .frame(maxWidth: SettingsDetailLayout.columnMaxWidth)
                .padding(.horizontal, SettingsDetailLayout.titleHorizontalInset - 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
