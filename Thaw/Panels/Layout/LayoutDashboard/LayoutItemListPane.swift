//
//  LayoutItemListPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// The Layout window's item list. It selects through the same model as the bars, so a row
/// and its glyph highlight together, and its menus and moves are the bars' own.
struct LayoutItemListPane: View {
    @Environment(AppState.self) private var appState
    let model: LayoutDashboardModel
    /// False while the window is away from the bar it edits: rows still read and select, but nothing moves.
    let isEditable: Bool

    @FocusState private var isFocused: Bool

    var body: some View {
        // Reading the item cache and the names' revision keeps the list current as the bar changes or an item is renamed.
        _ = appState.itemInventory.itemCache
        _ = MenuBarItemCustomNamesRevision.shared.value
        _ = model.membershipRevision
        let enabled = LayoutItemList.enabledSections(appState: appState)
        let shownScope = model.scope.section.map(enabled.contains) ?? true ? model.scope : .all
        let sections = LayoutItemList.sections(appState: appState, query: model.filterText, scope: shownScope)
        let rows = sections.flatMap(\.rows)
        let onlyItemIDs = MenuBarItemTooltip.onlyItemIDs(among: appState.itemInventory.managedItems)
        return VStack(spacing: 0) {
            LayoutItemListHeader(
                query: Bindable(model).filterText,
                scope: Binding(get: { shownScope }, set: { model.scope = $0 }),
                offered: LayoutItemListScope.offered(enabled: enabled),
                count: rows.count,
                filterAnchor: { model.filterAnchor = $0 }
            )
            .padding(ThawSpacing.base)
            Divider()
            list(sections: sections, rows: rows, onlyItemIDs: onlyItemIDs)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Menu bar items")
        // The bars rebuild on the same signal. Subscribed once: onReceive takes a new publisher on every
        // update, and this one sends its current value on subscribing, so each update caused the next.
        .onAppear {
            model.followSectionChanges(appState.menuBarManager.sectionLayoutChanges)
        }
        .onDisappear(perform: model.motion.stopFollowingSectionChanges)
        .onChange(of: model.filterText) {
            guard !model.filterText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            AccessibilityAnnouncements.post(LayoutItemListText.count(rows.count, isFiltered: true))
        }
    }

    private func list(sections: [LayoutItemListSection], rows: [LayoutItemListRow], onlyItemIDs: Set<String>) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(sections) { section in
                        if let name = section.name {
                            LayoutItemListHeading(
                                name: name,
                                isFirst: section.id == sections.first?.id,
                                isEditable: isEditable,
                                selection: model.selection,
                                motion: model.motion
                            )
                        }
                        ForEach(section.rows) { row in
                            rowView(row, in: section, rows: rows, isOnlyItem: onlyItemIDs.contains(row.id))
                        }
                    }
                }
                .coordinateSpace(.named(LayoutCheckboxSweep.coordinateSpace))
                .padding(ThawSpacing.base)
            }
            .modifier(LayoutListScrollTracking(motion: model.motion, proxy: proxy))
            .onGeometryChange(for: Int.self) { geometry in
                max(1, Int(geometry.size.height / LayoutDashboardMetrics.rowHeight) - 1)
            } action: { model.pageSize = $0 }
            .overlay {
                if sections.isEmpty {
                    ThawEmptyState(
                        systemImage: "magnifyingglass",
                        title: model.filterText.isEmpty ? "No items to list" : "No items match",
                        caption: model.filterText.isEmpty ? nil : "Try part of the item's name or the app that owns it."
                    )
                }
            }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onKeyPress(phases: .down) { press in
                guard let (command, extends) = LayoutItemListCommand.command(
                    for: press.key,
                    characters: press.characters,
                    modifiers: press.modifiers
                ) else { return .ignored }
                let isHandled = model.perform(command, extends: extends, rows: rows, isEditable: isEditable, appState: appState) { proxy.scrollTo($0) }
                return isHandled ? .handled : .ignored
            }
        }
    }

    private func rowView(_ row: LayoutItemListRow, in section: LayoutItemListSection, rows: [LayoutItemListRow], isOnlyItem: Bool) -> some View {
        LayoutItemListRowView(
            row: row,
            selection: model.selection,
            anchors: model.anchors,
            isEditable: isEditable,
            showsSectionBadge: section.name == nil || row.section == .alwaysHidden,
            isOnlyItem: isOnlyItem,
            motion: model.motion,
            shownRowIDs: { Set(rows.map(\.id)) },
            onTap: {
                // A click on a row leaves the filter, so Escape and the arrows reach the list.
                NSApp.keyWindow?.makeFirstResponder(nil)
                isFocused = true
            },
            onDragStart: { model.motion.startAutoscroll() },
            onMoved: { model.motion.noteMoved($0) },
            onSweep: { _, y in model.sweepChanged(from: row.id, to: y, rows: rows, isEditable: isEditable, appState: appState) },
            onSweepEnd: { model.sweepEnded(rows: rows, isEditable: isEditable, appState: appState) }
        )
        .id(row.id)
        .onGeometryChange(for: ClosedRange<CGFloat>.self) { proxy in
            let frame = proxy.frame(in: .named(LayoutCheckboxSweep.coordinateSpace))
            return frame.minY ... frame.maxY
        } action: { model.motion.rowSpans[row.id] = $0 }
        // Off-screen rows aren't laid out, so their last span goes stale.
        .onDisappear { model.motion.rowSpans[row.id] = nil }
    }
}

/// The list's filter and count, over a strip that picks the sections shown.
struct LayoutItemListHeader: View {
    @Binding var query: String
    @Binding var scope: LayoutItemListScope
    let offered: [LayoutItemListScope]
    let count: Int
    var filterAnchor: (NSView) -> Void = { _ in /* Does nothing until the owner sets it. */ }

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            HStack(spacing: ThawSpacing.base) {
                SettingsFilterField(prompt: "Filter items", clearLabel: "Clear filter", text: $query)
                    .background(LayoutFilterAnchor(register: filterAnchor))
                SettingsSearchResultCount(Text(LayoutItemListText.count(count, isFiltered: !query.trimmingCharacters(in: .whitespaces).isEmpty)))
                    .rollingNumber(count)
                    .fixedSize()
            }
            // A strip, because it narrows with the list; pills sized to their names don't.
            ThawTabStrip(selection: $scope, items: offered.map { ThawSegment($0, title: $0.title) })
                .accessibilityLabel("Show")
        }
    }
}

/// What follows the pointer while rows are dragged.
struct LayoutItemListDragPreview: View {
    let name: String
    let count: Int

    var body: some View {
        Text(count > 1 ? LayoutItemListText.dragged(count) : name)
            .font(ThawType.label)
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.tight)
            .background(.regularMaterial, in: Capsule())
    }
}

/// The list's own words, kept apart so tests can read them.
enum LayoutItemListText {
    static func count(_ count: Int, isFiltered: Bool) -> String {
        isFiltered
            ? inflected(AttributedString(localized: "^[\(count) match](inflect: true)", comment: "How many Layout list rows match the filter"))
            : inflected(AttributedString(localized: "^[\(count) item](inflect: true)", comment: "How many items the Layout list shows"))
    }

    static func sectionBadge(_ section: MenuBarSectionName) -> LocalizedStringResource {
        switch section {
        case .visible: "Visible"
        case .hidden: "Hidden"
        case .alwaysHidden: "Always Hidden"
        }
    }

    static func dragged(_ count: Int) -> String {
        inflected(AttributedString(localized: "^[\(count) item](inflect: true)", comment: "Label on several Layout list rows being dragged"))
    }

    private static func inflected(_ text: AttributedString) -> String {
        String(text.characters)
    }
}

/// An empty view behind the filter field that reports itself, for LayoutDashboardKeys.isEditingFilter.
struct LayoutFilterAnchor: NSViewRepresentable {
    let register: (NSView) -> Void

    func makeNSView(context _: Context) -> NSView {
        let view = NSView()
        register(view)
        return view
    }

    func updateNSView(_: NSView, context _: Context) { /* The view is registered once, in makeNSView. */ }
}
