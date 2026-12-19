//
//  SettingsPaneTabs.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// A page's tabs, in a section header so the grouped form gives them no card.
/// A search result opens the tab holding its section or its disclosure.
struct SettingsPaneTabs<Tab: ThawTab>: View {
    @Environment(AppState.self) private var appState
    @Binding var selection: Tab
    let tabs: [Tab]
    /// The tab that holds a search result's section, or nil when none does.
    let tabForSection: (String) -> Tab?
    /// The tab a search result's disclosure opens, or nil when none does.
    let tabForDisclosure: (AppNavigationState.SettingsDisclosure) -> Tab?

    init(
        selection: Binding<Tab>,
        tabs: [Tab],
        tabForSection: @escaping (String) -> Tab? = { _ in nil },
        tabForDisclosure: @escaping (AppNavigationState.SettingsDisclosure) -> Tab? = { _ in nil }
    ) {
        _selection = selection
        self.tabs = tabs
        self.tabForSection = tabForSection
        self.tabForDisclosure = tabForDisclosure
    }

    var body: some View {
        ThawSection {
            ThawTabStrip(selection: $selection, tabs: tabs)
                .frame(maxWidth: .infinity)
                // Room below the strip, so the next section's heading doesn't run into it.
                .padding(.bottom, ThawSpacing.base)
                .onChange(of: appState.navigationState.requestedSettingsSection, initial: true) { _, _ in
                    if let tab = SettingsSearchNavigation.consumeSection(
                        navigationState: appState.navigationState,
                        tabFor: tabForSection
                    ) {
                        selection = tab
                    }
                }
                .onChange(of: appState.navigationState.requestedSettingsDisclosure, initial: true) { _, _ in
                    if let tab = SettingsSearchNavigation.consumeDisclosure(
                        navigationState: appState.navigationState,
                        tabFor: tabForDisclosure
                    ) {
                        selection = tab
                    }
                }
        } content: {
            EmptyView()
        }
    }
}

/// A page's tabs above the open tab's rows. Simple Mode leaves these pages few rows, so it
/// shows every tab's rows in turn without the strip, and a search result scrolls to its row.
struct SettingsTabbedRows<Tab: ThawTab, Rows: View>: View {
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    @Binding var selection: Tab
    let tabs: [Tab]
    let tabForSection: (String) -> Tab?
    @ViewBuilder let rows: (Tab) -> Rows

    var body: some View {
        if isSimpleMode {
            ForEach(tabs, id: \.self, content: rows)
        } else {
            SettingsPaneTabs(selection: $selection, tabs: tabs, tabForSection: tabForSection)
            rows(selection)
        }
    }
}
