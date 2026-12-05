//
//  HotkeysSettingsPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import SwiftUI
import ThawUI

struct HotkeysSettingsPane: View {
    @Environment(AppState.self) var appState
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    let settings: HotkeysSettings
    @State private var tab = ShortcutsTab.visibility

    var body: some View {
        // Read here, not inside the alert's binding, so the pane observes it.
        let persistenceError = settings.lastPersistenceError

        // One tab per area, so a shortcut sits near its setting.
        let tabs = ShortcutsTab.offered(
            hasProfiles: !appState.profileManager.profiles.isEmpty,
            profilesOn: appState.profilesFeature.isOn,
            simpleMode: isSimpleMode
        )
        ThawForm {
            SettingsPaneTabs(
                selection: $tab,
                tabs: tabs,
                tabForSection: ShortcutsTab.init(section:)
            )
            .onChange(of: tabs) { _, tabs in
                // Deleting the last profile takes away the open tab, so the strip selects the first one again.
                if !tabs.contains(tab) {
                    tab = .visibility
                }
            }
            ThawSection {
                switch tabs.contains(tab) ? tab : .visibility {
                case .visibility:
                    hotkeyRecorder(forSection: .hidden)
                    hotkeyRecorder(forSection: .alwaysHidden)
                    hotkeyRecorder(forAction: .toggleSwap)
                        .fullModeOnly()
                    hotkeyRecorder(forAction: .toggleAutoRehide)
                    hotkeyRecorder(forAction: .toggleZenMode)
                        .fullModeOnly()
                    hotkeyRecorder(forAction: .toggleApplicationMenus)
                    hotkeyRecorder(forAction: .revealSystemMenuBar)
                case .menuBarItems:
                    hotkeyRecorder(forAction: .searchMenuBarItems)
                    Group {
                        hotkeyRecorder(forAction: .showItemHints)
                        MenuBarItemHotkeyList(
                            menuBarManager: appState.menuBarManager,
                            itemManager: appState.itemManager,
                            imageCache: appState.imageCache
                        )
                    }
                    .fullModeOnly()
                case .layout:
                    hotkeyRecorder(forAction: .toggleLayoutEditor)
                    hotkeyRecorder(forAction: .toggleLayoutWindow)
                case .thawBar:
                    hotkeyRecorder(forAction: .enableThawBar)
                case .profiles:
                    ForEach(appState.profileManager.profiles) { meta in
                        profileHotkeyRecorder(for: meta)
                    }
                }
            }
        }
        // The shortcut is written from a change callback that cannot throw, so
        // a failed write reaches the user here rather than only the log.
        .alert(
            "Couldn’t save shortcut",
            item: Binding(
                get: { persistenceError },
                set: { _ in settings.clearPersistenceError() }
            )
        ) { _ in
            Button("OK") { /* The alert dismisses itself, and its binding clears the error. */ }
        } message: { message in
            Text(message)
        }
    }

    @ViewBuilder
    private func hotkeyRecorder(forAction action: HotkeyAction) -> some View {
        if let hotkey = settings.hotkey(withAction: action) {
            HotkeyRecorder(hotkey: hotkey) {
                switch action {
                case .toggleHiddenSection:
                    Text("Show or hide hidden items")
                        .settingsSearchAnchor("hotkeys.toggleHiddenSection")
                case .toggleAlwaysHiddenSection:
                    Text("Show or hide Always Hidden items")
                        .settingsSearchAnchor("hotkeys.toggleAlwaysHiddenSection")
                case .toggleSwap:
                    Text("Swap shown and hidden items")
                        .settingsSearchAnchor("hotkeys.toggleSwap")
                case .searchMenuBarItems:
                    Text("Search menu bar items")
                        .settingsSearchAnchor("hotkeys.searchMenuBarItems")
                case .showItemHints:
                    Text("Open an item by letter")
                        .settingsSearchAnchor("hotkeys.showItemHints")
                case .revealSystemMenuBar:
                    Text("Reveal the menu bar")
                        .settingsSearchAnchor("hotkeys.revealSystemMenuBar")
                case .enableThawBar:
                    Text("Turn \(Constants.displayName) Bar on or off")
                        .settingsSearchAnchor("hotkeys.enableThawBar")
                case .toggleApplicationMenus:
                    Text("Hide or show app menus")
                        .settingsSearchAnchor("hotkeys.toggleApplicationMenus")
                case .toggleAutoRehide:
                    Text("Turn “Hide items again” on or off")
                        .settingsSearchAnchor("hotkeys.toggleAutoRehide")
                case .toggleZenMode:
                    Text("Toggle Zen Mode")
                        .settingsSearchAnchor("hotkeys.toggleZenMode")
                case .toggleLayoutEditor:
                    Text("Show Layout")
                        .settingsSearchAnchor("hotkeys.toggleLayoutEditor")
                case .toggleLayoutWindow:
                    Text("Show Layout in a window")
                        .settingsSearchAnchor("hotkeys.toggleLayoutWindow")
                case .profileApply, .openMenuBarItem:
                    EmptyView()
                }
            }
        }
    }

    @ViewBuilder
    private func profileHotkeyRecorder(for meta: ProfileMetadata) -> some View {
        if let hotkey = appState.profileManager.profileHotkeys[meta.id] {
            HotkeyRecorder(hotkey: hotkey) {
                Text(meta.name)
            }
        }
    }

    @ViewBuilder
    private func hotkeyRecorder(forSection name: MenuBarSection.Name) -> some View {
        // The saved setting, which the settings process has too. A section there never learns it.
        if name != .alwaysHidden || appState.settings.layout.isAlwaysHiddenSectionEnabled {
            if case .hidden = name {
                hotkeyRecorder(forAction: .toggleHiddenSection)
            } else if case .alwaysHidden = name {
                hotkeyRecorder(forAction: .toggleAlwaysHiddenSection)
            }
        }
    }
}

// MARK: - MenuBarItemHotkeyList

/// Per-item hotkeys that open an item's menu. Bindings for apps that are not
/// running stay listed so they can be cleared.
private struct MenuBarItemHotkeyList: View {
    let menuBarManager: MenuBarManager
    let itemManager: MenuBarItemManager
    let imageCache: MenuBarItemImageCache

    @State private var isExpanded = false
    @State private var rows: [Row] = []

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            if rows.isEmpty {
                Text("No menu bar items available")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, ThawSpacing.compact)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                    ForEach(rows, id: \.id) { row in
                        GridRow {
                            iconView(for: row)
                                .gridColumnAlignment(.center)
                            Text(row.name)
                                .lineLimit(1)
                                // Keep the spacer column from truncating it.
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(row.item != nil ? .primary : .secondary)
                            Text(row.bundle)
                                .font(ThawType.detail)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            // Absorbs the slack, pushing the recorder to the trailing edge.
                            Color.clear
                                .frame(maxWidth: .infinity, maxHeight: 1)
                            HotkeyRecorder(hotkey: row.hotkey) {
                                EmptyView()
                            }
                        }
                    }
                }
                .padding(.top, ThawSpacing.compact)
            }
        } label: {
            Text("Open menu bar items")
                .settingsSearchAnchor("hotkeys.openMenuBarItems")
        }
        // The image cache runs live capture only while the list is expanded.
        .onChange(of: isExpanded, initial: true) { _, expanded in
            imageCache.isItemHotkeyListExpanded = expanded
            rebuildRows()
        }
        .onChange(of: itemManager.itemCache) { rebuildRows() }
        .onChange(of: menuBarManager.itemHotkeys) { rebuildRows() }
        .onDisappear {
            imageCache.isItemHotkeyListExpanded = false
        }
        .task(id: isExpanded) {
            // Hidden sections are captured only on request, so prewarm them.
            guard isExpanded else { return }
            await imageCache.captureForItemHotkeyList()
        }
    }

    @ViewBuilder
    private func iconView(for row: Row) -> some View {
        if let capture = row.item.flatMap({ imageCache.capturesByTag[$0.tag] }) {
            // Captured size, not a square that would distort wide items.
            Image(decorative: capture.cgImage, scale: capture.scale)
        } else {
            // Absent items have no capture.
            Image(systemName: "questionmark.square.dashed")
                .resizable()
                .scaledToFit()
                .frame(height: 18)
                .foregroundStyle(.secondary)
        }
    }

    private struct Row {
        let id: String
        let name: String
        let bundle: String
        let item: MenuBarItem?
        let hotkey: Hotkey
    }

    private func makeRows() -> [Row] {
        // By section, reversed so the rightmost item (the clock) comes first.
        var rows = MenuBarSection.Name.allCases
            .flatMap { itemManager.managedItems(for: $0).reversed() }
            .filter { !$0.isControlItem && $0.sourcePID != nil }
            .uniqued(on: \.uniqueIdentifier)
            .compactMap { item -> Row? in
                guard let hotkey = menuBarManager.itemHotkeys[item.uniqueIdentifier] else { return nil }
                return Row(
                    id: item.uniqueIdentifier,
                    name: item.displayName,
                    bundle: item.tag.namespace.description,
                    item: item,
                    hotkey: hotkey
                )
            }
        let seen = Set(rows.map(\.id))

        // Bound items whose app is not running, sorted for a stable order.
        let customNames = Defaults.dictionary(forKey: .menuBarItemCustomNames) as? [String: String] ?? [:]
        let absent = menuBarManager.itemHotkeys
            .filter { id, hotkey in hotkey.keyCombination != nil && !seen.contains(id) }
            .map { (id: $0.key, hotkey: $0.value, name: lastKnownName(for: $0.key, customNames: customNames)) }
            .sorted { lhs, rhs in
                if lhs.name != rhs.name {
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                return lhs.id < rhs.id
            }
        for entry in absent {
            rows.append(Row(
                id: entry.id,
                name: entry.name,
                bundle: bundle(forIdentifier: entry.id),
                item: nil,
                hotkey: entry.hotkey
            ))
        }

        return rows
    }

    private func rebuildRows() {
        rows = makeRows()
    }

    /// Best-effort display name for an absent item: the saved custom name if
    /// present, otherwise the title component of its identifier.
    private func lastKnownName(for identifier: String, customNames: [String: String]) -> String {
        if let custom = customNames[identifier], !custom.isEmpty {
            return custom
        }
        // identifier is "namespace:title[:index]"; surface the title component.
        let parts = identifier.split(separator: ":")
        if parts.count >= 2 {
            return String(parts[1])
        }
        return identifier
    }

    /// The bundle (namespace) component of an item identifier.
    private func bundle(forIdentifier identifier: String) -> String {
        MenuBarItemTag.persistentIdentifierParts(identifier)?.namespace ?? identifier
    }
}

@MainActor
enum ShortcutsTab: CaseIterable, @MainActor ThawTab {
    case visibility
    case menuBarItems
    case layout
    case thawBar
    case profiles

    /// The tabs the page shows. Profiles has one only while Profiles is on, since
    /// its shortcuts aren't listened for while it is off, and once a profile is saved.
    /// Simple Mode has no profiles.
    static func offered(hasProfiles: Bool, profilesOn: Bool, simpleMode: Bool = false) -> [ShortcutsTab] {
        allCases.filter { $0 != .profiles || (hasProfiles && profilesOn && !simpleMode) }
    }

    /// The tab holding a search result's section.
    init?(section: String) {
        switch section {
        case "Visibility": self = .visibility
        case "Menu bar items": self = .menuBarItems
        case "Layout": self = .layout
        case "Thaw Bar": self = .thawBar
        default: return nil
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .visibility: SettingsNavigationIdentifier.visibility.localized
        case .menuBarItems: "Menu Bar Items"
        case .layout: SettingsNavigationIdentifier.menuBarLayout.localized
        case .thawBar: SettingsNavigationIdentifier.thawBar.localized
        case .profiles: SettingsNavigationIdentifier.profiles.localized
        }
    }

    var systemImage: String {
        switch self {
        case .visibility: "eye"
        case .menuBarItems: "magnifyingglass"
        case .layout: "rectangle.3.group"
        case .thawBar: "menubar.dock.rectangle"
        case .profiles: "person.crop.rectangle.stack"
        }
    }
}
