//
//  SettingsSidebarPaneList.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawModuleKit
import ThawUI

// MARK: - SettingsSidebarPanes

/// The sidebar's pages in groups, as in Floe: everyday pages, the modules that are on, Manage, then About.
enum SettingsSidebarPanes {
    /// One group of pages, under its heading when it has one.
    struct Group: Identifiable {
        let heading: String?
        let panes: [SettingsNavigationIdentifier]

        var id: SettingsNavigationIdentifier {
            panes[0]
        }
    }

    static let groups: [Group] = [
        Group(heading: nil, panes: [.general, .menuBarLayout, .visibility, .menuBarAppearance, .thawBar, .displays, .hotkeys]),
        Group(
            heading: String(localized: "Modules", comment: "A heading in the settings sidebar, over the pages of the modules that are switched on. The same name as the Modules page."),
            panes: [.profiles, .scripts, .triggers, .widgets]
        ),
        Group(
            heading: String(localized: "Manage", comment: "A heading in the settings sidebar, over the Modules, Privacy and Troubleshooting pages, which look after Thaw itself."),
            panes: [.modules, .privacy, .tools]
        ),
        Group(heading: nil, panes: [.about]),
    ]

    /// Every page, in sidebar order.
    static let all: [SettingsNavigationIdentifier] = groups.flatMap(\.panes)

    /// Pages that belong to a module, by the module. Each one leaves the
    /// sidebar while its module is off; Modules turns it back on.
    static let modulePanes: [SettingsNavigationIdentifier: ModuleIdentifier] = [
        .scripts: .scripts,
        .triggers: .triggers,
        .widgets: .widgets,
    ]

    /// Pages Simple Mode leaves out: the modules and their page.
    static let fullModeOnly: Set<SettingsNavigationIdentifier> = [
        .profiles, .scripts, .triggers, .widgets, .modules,
    ]

    /// The page Simple Mode opens when the open page is one it leaves out.
    static let simpleModeLanding = SettingsNavigationIdentifier.menuBarLayout

    /// Pages Simple Mode shows inside another, by that page: General takes Visibility and
    /// Displays' spacing, and Privacy, named Advanced there, takes Troubleshooting.
    static let simpleModeFolds: [SettingsNavigationIdentifier: SettingsNavigationIdentifier] = [
        .visibility: .general, .displays: .general, .tools: .privacy,
    ]

    /// The pages a Simple Mode page shows, itself first, then the pages it takes in sidebar order.
    static func simpleModeParts(of page: SettingsNavigationIdentifier) -> [SettingsNavigationIdentifier] {
        [page] + all.filter { simpleModeFolds[$0] == page }
    }

    /// Where a page shown inside another starts, so opening it scrolls there.
    static func simpleModeAnchor(of pane: SettingsNavigationIdentifier) -> String {
        "page.\(pane.rawValue)"
    }

    /// The pages whose module is switched off in Modules, Profiles included, and in Simple Mode the pages only the full
    /// settings show.
    static func panesTurnedOff(
        isEnabled: (ModuleIdentifier) -> Bool,
        profilesOn: Bool = true,
        simpleMode: Bool = false
    ) -> Set<SettingsNavigationIdentifier> {
        var off = Set(modulePanes.filter { !isEnabled($0.value) }.map(\.key))
        if !profilesOn {
            off.insert(.profiles)
        }
        if simpleMode {
            off.formUnion(fullModeOnly)
        }
        return off
    }

    /// The sidebar's rows with every page on.
    static let rows = rows(turnedOff: [])

    /// The sidebar's rows, headings included, without the pages that are
    /// turned off. A group left with no pages loses its heading too, and a
    /// group with no heading after another group opens with a gap. Simple Mode
    /// also leaves out the pages it shows inside others, and lists the few it
    /// keeps as one run, with no headings or gaps.
    static func rows(turnedOff: Set<SettingsNavigationIdentifier>, simpleMode: Bool = false) -> [SettingsSidebarRow] {
        var rows = [SettingsSidebarRow]()
        for group in groups {
            let pages = group.panes
                .filter { !turnedOff.contains($0) && !(simpleMode && simpleModeFolds[$0] != nil) }
                .map(SettingsSidebarRow.page)
            guard !pages.isEmpty else { continue }
            if simpleMode {
                rows += pages
                continue
            }
            if let heading = group.heading {
                rows.append(.heading(heading))
            } else if !rows.isEmpty {
                rows.append(.gap)
            }
            rows += pages
        }
        return rows
    }

    /// Whether the open page shows as selected. Not while search results show, so a click on any
    /// row ends the search, and not for a page outside the sidebar.
    static func showsSelection(current: SettingsNavigationIdentifier, isSearching: Bool) -> Bool {
        !isSearching && all.contains(current)
    }

    /// Opens a page from the sidebar. The search is cleared first: the page
    /// may already be selected, and a leftover search would keep the detail
    /// column on results.
    static func open(_ pane: SettingsNavigationIdentifier, searchModel: SearchModel, navigationState: AppNavigationState) {
        searchModel.searchText = ""
        SettingsSearchNavigation.selectSidebarPane(pane, navigationState: navigationState)
    }
}

/// One row of the sidebar: a page to select, the heading over a group, or
/// the space before a group without one.
typealias SettingsSidebarRow = ThawSidebarRow<SettingsNavigationIdentifier>

// MARK: - SettingsSidebarPaneList

/// The shared sidebar with Thaw's pages, on the default gold selection.
struct SettingsSidebarPaneList: View {
    @Environment(SearchModel.self) private var searchModel
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    let navigationState: AppNavigationState
    /// Pages whose module is off, left out of the list.
    var turnedOff: Set<SettingsNavigationIdentifier> = []
    @State private var newPages: Set<SettingsNavigationIdentifier> = []

    private var isSearching: Bool {
        !searchModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var rows: [SettingsSidebarRow] {
        SettingsSidebarPanes.rows(turnedOff: turnedOff, simpleMode: isSimpleMode)
    }

    var body: some View {
        let current = navigationState.settingsNavigationIdentifier
        ThawSidebar(
            rows: rows,
            current: current,
            showsSelection: SettingsSidebarPanes.showsSelection(current: current, isSearching: isSearching),
            select: { SettingsSidebarPanes.open($0, searchModel: searchModel, navigationState: navigationState) },
            title: {
                let title = Text($0.title(simpleMode: isSimpleMode))
                return newPages.contains($0) ? NewFeatures.tagged(title) : title
            },
            spokenTitle: { String(localized: $0.title(simpleMode: isSimpleMode)) },
            icon: { $0.iconResource(simpleMode: isSimpleMode).view }
        )
        .onChange(of: current, initial: true) { _, page in
            NewFeatures.markSeen(page, simpleMode: isSimpleMode)
            newPages = NewFeatures.unseenPages(simpleMode: isSimpleMode)
        }
        .onChange(of: isSimpleMode) { newPages = NewFeatures.unseenPages(simpleMode: isSimpleMode) }
    }
}
