//
//  LayoutDetailTabs.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The lists under the bars, one at a time: Options, Groups, Spacers, Apple's Items and Your Items.
/// Search results switch to the tab that holds them. The Layout window leaves Options out.
struct LayoutDetailTabs: View {
    @Environment(AppState.self) private var appState
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    let itemManager: MenuBarItemManager
    let canArrangeLayout: Bool
    let isHidingUnavailable: Bool
    var includesOptions = true
    /// Shows this tab without the tab bar, for a window that switches tabs itself.
    var fixedTab: LayoutDetailTab?
    /// Makes the Groups list a navigator for the Layout window's selection.
    var groupNavigation: LayoutGroupNavigation?

    @State private var tab: LayoutDetailTab?

    var body: some View {
        let settings = appState.settings.layout
        let offered = LayoutDetailTab.offered(canArrangeLayout: canArrangeLayout, simpleMode: isSimpleMode)
        let tabs = includesOptions ? offered : offered.filter { $0 != .options }
        let selected = fixedTab ?? tab.flatMap { tabs.contains($0) ? $0 : nil } ?? tabs[0]
        if fixedTab == nil, tabs.count > 1 {
            SettingsPaneTabs(
                selection: Binding(get: { selected }, set: { tab = $0 }),
                tabs: tabs,
                tabForDisclosure: { LayoutDetailTab.tab(for: $0) }
            )
        }
        ThawPageSwap(index: tabs.firstIndex(of: selected) ?? 0) {
            switch selected {
            case .groups:
                MenuBarLayoutGroupsSection(navigation: groupNavigation)
            case .spacers:
                ThawSection {
                    NewFeatureLabel("Spacers")
                } content: {
                    LayoutSpacersRows(spacerManager: appState.spacerManager, undoManager: appState.layoutUndo)
                }
                .thawAnimation(ThawMotion.settle, value: appState.spacerManager.spacers.map(\.id))
                .settingsSearchAnchor("layout.spacers")
            case .appleItems:
                ControlCenterReplacementsSection(settings: settings)
            case .yourItems:
                CustomMenuBarItemsSection(customItems: appState.customItems)
                CustomItemsPanelSection(customItems: appState.customItems)
            case .options:
                LayoutSectionOptions(settings: settings, isHidingUnavailable: isHidingUnavailable)
                LeadingBarSection(store: appState.leadingBar.store)
                HidingMethodSection(settings: settings)
                if canArrangeLayout {
                    LayoutResetControls(
                        itemManager: itemManager,
                        controlItemsDisabled: itemManager.areControlItemsMissing,
                        alwaysHiddenEnabled: settings.enableAlwaysHiddenSection
                    )
                }
            }
        }
    }
}
