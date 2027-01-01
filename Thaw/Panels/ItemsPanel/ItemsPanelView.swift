//
//  ItemsPanelView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// What the panel shows and does, handed in by whoever opens it.
struct ItemsPanelSource {
    var menuBarItems: () -> [CustomMenuBarItem]
    var groups: () -> [CustomItemsPanelContents.Group]
    var icon: (CustomMenuBarItem) -> NSImage?
    var badge: (CustomMenuBarItem) -> String?
    /// Read at each opening; nil on a Mac without a battery.
    var battery: () -> ItemsPanelBattery? = { nil }
    var run: (CustomItemAction) -> Void
    var openSettings: () -> Void
}

@MainActor
@Observable
final class ItemsPanelState {
    var focus: UUID?
    var expanded = Set<UUID>()
    /// The height the panel can take where it opened.
    var room: CGFloat?
    var battery: ItemsPanelBattery?
}

/// All of the user's own items on one sheet of glass that flows out of the menu bar.
struct ItemsPanelView: View {
    let source: ItemsPanelSource
    let state: ItemsPanelState
    let press: (ItemsPanelRow) -> Void
    let openSettings: () -> Void

    /// Rows past this many scroll until the panel has measured the room it has.
    private static let rowsBeforeScrolling = 12

    var body: some View {
        let sections = ItemsPanelRows.sections(menuBar: source.menuBarItems(), groups: source.groups(), expanded: state.expanded)
        VStack(alignment: .leading, spacing: 0) {
            if let battery = state.battery {
                batteryLine(battery)
                PanelDivider()
            }
            if sections.isEmpty {
                empty
            } else {
                PanelListArea(
                    scrollsByCount: sections.reduce(0) { $0 + $1.rows.count } > Self.rowsBeforeScrolling,
                    room: state.room,
                    focusedApp: state.focus?.uuidString
                ) {
                    list(sections)
                }
            }
        }
        .padding(.vertical, ThawSpacing.base)
        .frame(width: PanelMetrics.width)
        .coordinateSpace(.named(PanelMetrics.panelSpace))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, ItemsPanelPlacement.shape.flare)
        .panelGlass(in: ItemsPanelPlacement.shape)
    }

    private func batteryLine(_ battery: ItemsPanelBattery) -> some View {
        HStack(spacing: ThawSpacing.base) {
            Image(systemName: battery.symbol)
                .frame(width: PanelMetrics.chip)
                .accessibilityHidden(true)
            Text(verbatim: battery.summary)
            Spacer(minLength: 0)
            Text(verbatim: battery.level)
                .foregroundStyle(ThawInk.supporting)
                .monospacedDigit()
        }
        .panelRowPadding()
        .accessibilityElement(children: .combine)
    }

    private func list(_ sections: [ItemsPanelSection]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(sections) { section in
                if section.id != sections.first?.id {
                    PanelDivider()
                }
                if !section.title.isEmpty {
                    PanelSectionHeader(title: Text(verbatim: section.title))
                }
                ForEach(section.rows) { row in
                    self.row(row)
                        .id(row.id.uuidString)
                }
            }
        }
    }

    private func row(_ row: ItemsPanelRow) -> some View {
        let isExpanded = state.expanded.contains(row.id)
        return PanelActionRow(
            title: Text(verbatim: row.title),
            accessory: accessory(of: row, isExpanded: isExpanded),
            isFocused: state.focus == row.id,
            action: { press(row) },
            leading: { icon(of: row) }
        )
        .accessibilityValue(row.press == .expand ? (isExpanded ? Text("Expanded") : Text("Collapsed")) : Text(verbatim: ""))
    }

    private func accessory(of row: ItemsPanelRow, isExpanded: Bool) -> Text? {
        if row.press == .expand {
            return Text(Image(systemName: isExpanded ? "chevron.up" : "chevron.down")).font(.caption)
        }
        return row.item.flatMap(source.badge).map { Text(verbatim: $0) }
    }

    @ViewBuilder
    private func icon(of row: ItemsPanelRow) -> some View {
        if let image = row.item.flatMap(source.icon) {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: PanelMetrics.appIcon, height: PanelMetrics.appIcon)
                .frame(width: PanelMetrics.chip)
                .accessibilityHidden(true)
        } else {
            PanelChipSpace()
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            Text("No items yet. Add apps, files, links or Shortcuts in Settings.")
                .foregroundStyle(ThawInk.supporting)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, ThawSpacing.inset)
            PanelActionRow(title: Text("Open Settings…"), action: openSettings) {
                PanelIcon(systemName: "gearshape", isActive: false)
            }
        }
    }
}
