//
//  HotkeysSettingsPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

struct HotkeysSettingsPane: View {
    @Environment(AppState.self) var appState
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    let settings: HotkeysSettings
    @State private var tab = ShortcutsTab.visibility
    @State private var query = ""
    @State private var filter = ShortcutFilter.all
    @State private var itemRows: [MenuBarItemHotkeyRow] = []
    @State private var isItemListExpanded = false

    var body: some View {
        // Read here, not inside the alert's binding, so the pane observes it.
        let persistenceError = settings.lastPersistenceError

        // One tab per area, so a shortcut sits near its setting.
        let tabs = ShortcutsTab.offered(
            hasProfiles: !appState.profileManager.profiles.isEmpty,
            profilesOn: appState.profilesFeature.isOn,
            simpleMode: isSimpleMode
        )
        let shownTab = tabs.contains(tab) ? tab : .visibility
        let rows = ShortcutRow.rows(
            on: tabs,
            settings: settings,
            simpleMode: isSimpleMode,
            // The saved setting, which the settings process has too. A section there never learns it.
            alwaysHiddenOn: appState.settings.layout.isAlwaysHiddenSectionEnabled,
            items: itemRows,
            profiles: appState.profileManager.profiles,
            profileHotkeys: appState.profileManager.profileHotkeys
        )
        let notes = ShortcutRow.duplicateNotes(rows)
        let search = ShortcutQuery(query)
        // Simple Mode has a handful of shortcuts, listed without tabs or a filter.
        let results = isSimpleMode || (search.isEmpty && filter == .all) ? nil : ShortcutRow.results(rows, query: search, filter: filter)
        let needsItemPictures = results.map { $0.contains { $0.rows.contains(where: \.isItem) } }
            ?? (shownTab.listsItems(simpleMode: isSimpleMode) && isItemListExpanded)

        ThawForm {
            if isSimpleMode {
                ThawSection {
                    ForEach(rows) { shortcut($0, note: notes[$0.id]) }
                }
            } else {
                ShortcutsFilterBar(query: $query, filter: $filter)
                if let results {
                    ShortcutResults(groups: results, query: query, filter: filter) { shortcut($0, note: notes[$0.id]) }
                } else {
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
                        ForEach(rows.filter { $0.tab == shownTab && !$0.isItem }) { shortcut($0, note: notes[$0.id]) }
                        if shownTab.listsItems(simpleMode: isSimpleMode) {
                            MenuBarItemHotkeyList(rows: itemRows, notes: notes, imageCache: appState.imageCache, isExpanded: $isItemListExpanded)
                        }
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
        .onChange(of: appState.itemManager.itemCache, initial: true) { rebuildItemRows() }
        .onChange(of: appState.menuBarManager.itemHotkeys) { rebuildItemRows() }
        // The image cache runs live capture only while item rows show.
        .onChange(of: needsItemPictures, initial: true) { _, needed in
            appState.imageCache.isItemHotkeyListExpanded = needed
        }
        .task(id: needsItemPictures) {
            // Hidden sections are captured only on request, so prewarm them.
            guard needsItemPictures else { return }
            await appState.imageCache.captureForItemHotkeyList()
        }
        .onDisappear {
            appState.imageCache.isItemHotkeyListExpanded = false
        }
        .onChange(of: appState.navigationState.requestedSettingsSection) { _, section in
            // A settings search result opens its tab, which the filtered list stands in for.
            if section.flatMap(ShortcutsTab.init(section:)) != nil {
                query = ""
                filter = .all
            }
        }
    }

    @ViewBuilder
    private func shortcut(_ row: ShortcutRow, note: String?) -> some View {
        switch row.kind {
        case let .action(action):
            if let settingsRow = action.settingsRow {
                ShortcutNoted(note: note) {
                    HotkeyRecorder(hotkey: row.hotkey) {
                        Text(settingsRow.title)
                            .settingsSearchAnchor(settingsRow.anchor)
                    }
                }
            }
        case let .profile(meta):
            ShortcutNoted(note: note) {
                HotkeyRecorder(hotkey: row.hotkey) {
                    Text(meta.name)
                }
            }
        case let .item(item):
            MenuBarItemHotkeyRowView(row: item, note: note, imageCache: appState.imageCache)
        }
    }

    private func rebuildItemRows() {
        itemRows = MenuBarItemHotkeyRow.rows(itemManager: appState.itemManager, itemHotkeys: appState.menuBarManager.itemHotkeys)
    }
}

// MARK: - Filtering

/// The page's filter field, with which shortcuts to list beside it.
private struct ShortcutsFilterBar: View {
    @Binding var query: String
    @Binding var filter: ShortcutFilter

    var body: some View {
        ThawSection(isBordered: false) {
            HStack(spacing: ThawSpacing.base) {
                SettingsFilterField(prompt: "Filter shortcuts", clearLabel: "Clear filter", text: $query)
                ThawPillPicker(
                    selection: $filter,
                    options: ShortcutFilter.allCases.map { ThawPillPicker.Option($0, title: $0.title) }
                )
                .accessibilityLabel("Show")
                .fixedSize()
            }
        }
    }
}

/// The shortcuts the filter leaves, from every tab, under the tabs' names. Rows are the tabs' own, so a shortcut can
/// be recorded here too.
private struct ShortcutResults<Row: View>: View {
    let groups: [ShortcutGroup]
    let query: String
    let filter: ShortcutFilter
    @ViewBuilder let row: (ShortcutRow) -> Row

    var body: some View {
        if groups.isEmpty {
            ThawSection {
                Text(Self.emptyLine(query: query, filter: filter))
                    .foregroundStyle(ThawInk.supporting)
            }
        } else {
            ForEach(groups) { group in
                ThawSection(group.tab.title) {
                    ForEach(group.rows, content: row)
                }
            }
        }
    }

    private static func emptyLine(query: String, filter: ShortcutFilter) -> LocalizedStringResource {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return "No shortcuts match “\(trimmed)”"
        }
        return filter == .assigned ? "No shortcuts are assigned" : "Every shortcut is assigned"
    }
}

/// A row with, under it, the other shortcuts that use its keys. Shown whatever the descriptions setting says, since it
/// explains a shortcut that may not work.
private struct ShortcutNoted<Row: View>: View {
    let note: String?
    @ViewBuilder let row: () -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: .annotationDefaultSpacing) {
            row()
            if let note {
                ShortcutNoteLine(note: note)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The duplicate's line, with the warning triangle System Settings marks a clashing shortcut with.
private struct ShortcutNoteLine: View {
    let note: String

    var body: some View {
        Label {
            Text(note)
                .foregroundStyle(ThawInk.supporting)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
        }
        .font(ThawType.sublabel)
    }
}

// MARK: - MenuBarItemHotkeyList

/// Per-item hotkeys that open an item's menu, behind a disclosure.
private struct MenuBarItemHotkeyList: View {
    let rows: [MenuBarItemHotkeyRow]
    let notes: [String: String]
    let imageCache: MenuBarItemImageCache
    @Binding var isExpanded: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            if rows.isEmpty {
                Text("No menu bar items available")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, ThawSpacing.compact)
            } else {
                // One row per item, as System Settings lists apps: the name truncates before the recorder moves.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        MenuBarItemHotkeyRowView(row: row, note: notes["item.\(row.id)"], imageCache: imageCache)
                            .padding(.vertical, ThawSpacing.compact)
                        if row.id != rows.last?.id {
                            Divider()
                        }
                    }
                }
                .padding(.top, ThawSpacing.compact)
            }
        } label: {
            Text("Open menu bar items")
                .settingsSearchAnchor("hotkeys.openMenuBarItems")
        }
    }
}

/// One item's shortcut: its picture, name and bundle beside the recorder. An item whose app isn't running is dimmed
/// and says so, and its shortcut can still be cleared.
private struct MenuBarItemHotkeyRowView: View {
    let row: MenuBarItemHotkeyRow
    let note: String?
    let imageCache: MenuBarItemImageCache

    var body: some View {
        // The item is the recorder's label, so the form gives the recorder the column the page's other shortcuts have.
        HotkeyRecorder(hotkey: row.hotkey) {
            HStack(spacing: ThawSpacing.inset) {
                icon
                VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                    HStack(spacing: ThawSpacing.compact) {
                        Text(row.name)
                            .lineLimit(1)
                            .foregroundStyle(row.isRunning ? .primary : .secondary)
                        if !row.isRunning {
                            ThawBadge("Not running")
                        }
                    }
                    Text(row.bundle)
                        .font(ThawType.detail)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let note {
                        ShortcutNoteLine(note: note)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var icon: some View {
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
    /// Simple Mode has no profiles and none of the Layout shortcuts.
    static func offered(hasProfiles: Bool, profilesOn: Bool, simpleMode: Bool = false) -> [ShortcutsTab] {
        allCases.filter { tab in
            switch tab {
            case .profiles: hasProfiles && profilesOn && !simpleMode
            case .layout: !simpleMode
            case .visibility, .menuBarItems, .thawBar: true
            }
        }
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
