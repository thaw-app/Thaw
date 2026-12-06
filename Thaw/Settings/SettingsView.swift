//
//  SettingsView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

// MARK: - SettingsView

struct SettingsView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let appState: AppState
    let navigationState: AppNavigationState
    let generalSettings: GeneralSettings

    /// Shared settings search state, driving the detail header's search field
    /// the single search entry point. The sidebar is navigation only, so
    /// results take over the detail column rather than the pane list.
    @State private var searchModel = SearchModel()
    @State private var paneHistory = SettingsPaneHistory()

    private var isSearching: Bool {
        !searchModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        // Simple Mode is the same window with fewer pages and rows, so both modes share one layout.
        fullSettingsScreen
            .frame(
                minWidth: SettingsWindowMetrics.fullMinimum.width,
                minHeight: SettingsWindowMetrics.fullMinimum.height
            )
            .environment(\.settingsDescriptionsVisible, generalSettings.showSettingDescriptions)
            .environment(\.settingsSimpleMode, generalSettings.simpleMode)
            .settingsTheme(generalSettings.settingsAppearance, drawsBackground: true)
            .environment(searchModel)
            // The toolbar names the pane. Cleared here so the window never falls back to the scene's title.
            .navigationTitle("")
            .onWindowChange { window in
                if let window {
                    appState.settingsProcessHost.appWindowOpened(window)
                    SettingsWindowDiagnostics.logWhenLaidOut(window, isSimpleMode: generalSettings.simpleMode)
                }
            }
            .disablesAnimations(when: reduceMotion)
    }

    private var fullSettingsScreen: some View {
        @Bindable var searchModel = searchModel
        // The system toolbar is the pane header. It stays put while the form scrolls and blurs under it, and carries
        // the search field and the overflow menu on its trailing edge.
        return ThawSettingsShell(title: Text(toolbarTitle), subtitle: toolbarSubtitle, sidebarMaxWidth: 250) {
            sidebar
        } detail: {
            detailContent
                .modifier(SettingsSearchScroller(navigationState: navigationState))
                .onChange(of: navigationState.settingsNavigationIdentifier) { previous, _ in paneHistory.record(leaving: previous) }
                .background {
                    // History's shortcuts live in the content, not on the
                    // toolbar buttons: a toolbar item that carries a
                    // keyboardShortcut is vended with focused values every
                    // layout pass, and AppKit refuses the 406th constraints pass.
                    Button("Back") {
                        paneHistory.goBack(from: navigationState.settingsNavigationIdentifier, navigationState: navigationState)
                    }
                    .keyboardShortcut("[", modifiers: .command)
                    .disabled(paneHistory.back.isEmpty)
                    .hidden()
                    Button("Forward") {
                        paneHistory.goForward(from: navigationState.settingsNavigationIdentifier, navigationState: navigationState)
                    }
                    .keyboardShortcut("]", modifiers: .command)
                    .disabled(paneHistory.forward.isEmpty)
                    .hidden()
                }
        } toolbar: {
            // History on the leading edge, the overflow menu beside search.
            ToolbarItemGroup(placement: .navigation) {
                SettingsHistoryButtons(history: paneHistory, navigationState: navigationState)
            }
            if generalSettings.simpleMode {
                // A labelled way out, so leaving Simple Mode doesn't depend on finding the overflow menu.
                ToolbarItem(placement: .primaryAction) {
                    Button("All Settings") {
                        generalSettings.simpleMode = false
                    }
                    .help("Leave Simple Mode and show every settings page")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                SettingsOverflowMenu(appState: appState, generalSettings: generalSettings)
            }
        }
        .settingsSearchField(
            text: $searchModel.searchText,
            placement: .toolbar,
            prompt: "Search",
            findLabel: "Find"
        )
    }

    private var toolbarTitle: LocalizedStringResource {
        isSearching ? "Search" : navigationState.settingsNavigationIdentifier.localized
    }

    private var toolbarSubtitle: Text {
        isSearching ? Text(verbatim: "") : Text(navigationState.settingsNavigationIdentifier.subtitle)
    }

    @ViewBuilder
    private var detailContent: some View {
        if isSearching {
            SettingsSearchResults(navigationState: navigationState)
                .id("search")
                .transition(paneTransition)
        } else {
            settingsPane
                .id(navigationState.settingsNavigationIdentifier)
                .transition(paneTransition)
                // The toolbar names the pane; the pane's own title slot stays
                // empty so nothing prints it twice.
                .environment(\.settingsPaneTitle, nil)
        }
    }

    private var paneTransition: AnyTransition {
        // Insertion-only: cross-fading two full panes doubles the glass and
        // material layers WindowServer composites for the whole fade, which
        // reads as pane-switch lag. Removing the old pane instantly keeps one
        // pane's glass on screen. Reduce Motion shortens the fade to 0.12 s.
        .asymmetric(
            insertion: .fade(reduceMotion: reduceMotion, animation: ThawMotion.pane),
            removal: .identity
        )
    }

    // No window-chrome or surface overrides here on purpose: the sidebar keeps
    // AppKit's own source-list material and the detail column its window
    // background, which is what a stock settings window looks like.

    private var sidebar: some View {
        SettingsSidebar(
            appState: appState,
            navigationState: navigationState,
            generalSettings: appState.settings.general
        )
    }

    @ViewBuilder
    private var settingsPane: some View {
        switch navigationState.settingsNavigationIdentifier {
        case .menuBarLayout:
            MenuBarLayoutSettingsPane(itemManager: appState.itemManager)
        case .visibility:
            MenuBarAccessPane(settings: appState.settings.visibility)
        case .thawBar:
            ThawBarSettingsPane(displaySettings: appState.settings.displaySettings)
        case .menuBarAppearance:
            MenuBarAppearanceSettingsPane(appearanceManager: appState.appearanceManager)
        case .widgets:
            WidgetsSettingsPane()
        case .profiles:
            ProfileSettingsPane(profileManager: appState.profileManager)
        case .hotkeys:
            HotkeysSettingsPane(settings: appState.settings.hotkeys)
        case .triggers:
            TriggersSettingsPane()
        case .displays:
            DisplaySettingsPane(displaySettings: appState.settings.displaySettings)
        case .general:
            GeneralSettingsPane(settings: appState.settings.general)
        case .privacy:
            PrivacySettingsPane(
                updatesManager: appState.updatesManager,
                privacySettings: appState.settings.privacy
            )
        case .tools:
            ToolsSettingsPane(settings: appState.settings.tools)
        case .modules:
            ModulesSettingsPane(moduleHost: appState.moduleHost, profiles: appState.profilesFeature)
        case .about:
            ThawAboutPane(updatesManager: appState.updatesManager)
        case .scripts:
            ScriptsSettingsPane()
        }
    }
}

// MARK: - SettingsDetailHeader

/// The toolbar's overflow menu: window-level switches that have no pane of their own.
/// Anything with a row in a pane stays out, so each setting has one home.
private struct SettingsOverflowMenu: View {
    let appState: AppState
    let generalSettings: GeneralSettings

    var body: some View {
        @Bindable var generalSettings = generalSettings
        let menuBarManager = appState.menuBarManager
        Menu {
            if !generalSettings.simpleMode {
                Button(menuBarManager.isSwapped ? "Swap Back" : "Swap Shown and Hidden Items") {
                    menuBarManager.toggleSwap()
                }
                Button(menuBarManager.isZenModeActive ? "Leave Zen Mode" : "Zen Mode") {
                    menuBarManager.toggleZenMode()
                }
                Divider()
            }
            Toggle("Simple Mode", isOn: $generalSettings.simpleMode)
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
        .menuIndicator(.hidden)
    }
}

// MARK: - SettingsSearchResults

/// Search results in the detail column, on the same reading width as the
/// panes they stand in for.
private struct SettingsSearchResults: View {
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
                    SettingsSearchNavigation.selectSearchResult(
                        entry,
                        navigationState: navigationState,
                        query: &searchModel.searchText
                    )
                }
                .frame(maxWidth: SettingsDetailLayout.columnMaxWidth)
                .padding(.horizontal, SettingsDetailLayout.titleHorizontalInset - 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - SettingsSidebar

/// The sidebar column: the list of pages, at Floe's width.
///
/// The pane header names the pane; the sidebar only lists where to go.
private struct SettingsSidebar: View {
    @Environment(SearchModel.self) private var searchModel
    let appState: AppState
    let navigationState: AppNavigationState
    let generalSettings: GeneralSettings

    var body: some View {
        let turnedOff = SettingsSidebarPanes.panesTurnedOff(
            isEnabled: appState.moduleHost.isEnabled,
            profilesOn: appState.profilesFeature.isOn,
            simpleMode: generalSettings.simpleMode
        )
        SettingsSidebarPaneList(navigationState: navigationState, turnedOff: turnedOff)
            .onChange(of: generalSettings.simpleMode, initial: true) { _, isSimpleMode in
                searchModel.isSimpleMode = isSimpleMode
            }
            .onChange(of: turnedOff, initial: true) { _, turnedOff in
                searchModel.turnedOffPanes = turnedOff
                leaveFullOnlyPane(turnedOff: turnedOff)
            }
            // History and links can still name a page Simple Mode leaves out.
            .onChange(of: navigationState.settingsNavigationIdentifier) {
                leaveFullOnlyPane(turnedOff: turnedOff)
            }
    }

    private func leaveFullOnlyPane(turnedOff: Set<SettingsNavigationIdentifier>) {
        let current = navigationState.settingsNavigationIdentifier
        if generalSettings.simpleMode, SettingsSidebarPanes.fullModeOnly.contains(current), turnedOff.contains(current) {
            navigationState.settingsNavigationIdentifier = SettingsSidebarPanes.simpleModeLanding
        }
    }
}

// MARK: - Toolbar pieces

/// Back and forward through the panes visited in this window, like a
/// browser, so a detour to check one setting is one click back.
@MainActor
@Observable
final class SettingsPaneHistory {
    private(set) var back: [SettingsNavigationIdentifier] = []
    private(set) var forward: [SettingsNavigationIdentifier] = []
    /// Set while a history move is changing the pane, so the change is not
    /// recorded as a new visit.
    private var isTravelling = false

    func record(leaving pane: SettingsNavigationIdentifier) {
        guard !isTravelling else { return }
        back.append(pane)
        if back.count > 50 {
            back.removeFirst()
        }
        forward.removeAll()
    }

    func goBack(from current: SettingsNavigationIdentifier, navigationState: AppNavigationState) {
        guard let target = back.popLast() else { return }
        forward.append(current)
        travel(to: target, navigationState: navigationState)
    }

    func goForward(from current: SettingsNavigationIdentifier, navigationState: AppNavigationState) {
        guard let target = forward.popLast() else { return }
        back.append(current)
        travel(to: target, navigationState: navigationState)
    }

    private func travel(to pane: SettingsNavigationIdentifier, navigationState: AppNavigationState) {
        isTravelling = true
        SettingsSearchNavigation.selectSidebarPane(pane, navigationState: navigationState)
        isTravelling = false
    }
}

private struct SettingsHistoryButtons: View {
    let history: SettingsPaneHistory
    let navigationState: AppNavigationState

    var body: some View {
        Button {
            history.goBack(from: navigationState.settingsNavigationIdentifier, navigationState: navigationState)
        } label: {
            Label("Back", systemImage: "chevron.backward")
        }
        .disabled(history.back.isEmpty)
        .help("Back")

        Button {
            history.goForward(from: navigationState.settingsNavigationIdentifier, navigationState: navigationState)
        } label: {
            Label("Forward", systemImage: "chevron.forward")
        }
        .disabled(history.forward.isEmpty)
        .help("Forward")
    }
}
