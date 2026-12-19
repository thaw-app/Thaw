//
//  WorkshopModel+Drawn.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// What the stage and the library draw, read from the model's state.
extension WorkshopModel {
    var alwaysHiddenEnabled: Bool {
        content.sections.contains(.alwaysHidden)
    }

    /// The sections' apps in bar order, with each move drawn where it went and a dragged handle's apps on their new side.
    var rows: [WorkshopRow] {
        let rows = WorkshopPending.rows(content.sections, content: content, pending: pending)
        return handle?.rows(rows) ?? rows
    }

    /// Where the stage draws each app, by app ID.
    var shownSections: [String: MenuBarSectionName] {
        rows.reduce(into: [:]) { sections, row in
            for id in row.ids {
                sections[id] = row.section
            }
        }
    }

    var bar: WorkshopBar {
        WorkshopBar(
            rows: rows,
            widths: widths,
            reveal: drawnReveal,
            stageWidth: stageFrame.width,
            carried: drag?.ids ?? [],
            gap: drag?.gap
        )
    }

    /// How much of the bar the stage draws. The Pocket's rests as the real one does, with only the Visible apps.
    private var drawnReveal: WorkshopReveal {
        guard style == .sections else { return .collapsed }
        return alwaysHiddenEnabled || reveal.shown != .alwaysHidden ? reveal.shown : .hidden
    }

    var libraryApps: [IconPaneApp] {
        let barOrder = WorkshopReveal.alwaysHidden.sections.flatMap { section in rows.first { $0.section == section }?.ids ?? [] }
        return WorkshopLibrary.apps(in: content, sections: shownSections, filter: filter, query: query, sort: sort, barOrder: barOrder)
    }

    /// What each filter pill would show with the query as typed.
    var filterCounts: [WorkshopFilter: Int] {
        WorkshopLibrary.counts(in: content, sections: shownSections, query: query)
    }

    var chosen: [IconPaneApp] {
        selection.chosen(in: content.apps)
    }

    var strip: WorkshopStrip {
        WorkshopStrip(chosen: chosen, content: content, shown: shownSections)
    }

    var handleMessage: WorkshopHandleMessage? {
        handle.flatMap(WorkshopHandleMessage.init)
    }

    /// The app a stage drag would hide, while it is over the stage or could be. The Pocket hides into its tray.
    var hiding: (name: String, isTargeted: Bool)? {
        guard style == .sections, let drag, drag.origin == .stage, drag.accepts(.hide), let app = drag.apps.first else { return nil }
        return (app.name, drag.target == .hide)
    }

    /// The bar scrolls under this while it is near an end.
    var dragPointer: CGPoint? {
        drag?.location ?? handlePointer
    }

    func app(_ id: String) -> IconPaneApp? {
        content.apps.first { $0.id == id }
    }

    /// A section's items left to right, as the item inspector and menu want them.
    func items(in section: MenuBarSectionName) -> [MenuBarItem] {
        content.apps(in: section).flatMap { items[$0.id] ?? [$0.item] }
    }

    /// Thaw's spacers, group folders and modules stay off the stage and out of the library: they aren't apps, and
    /// the Layout window arranges them.
    static func isApp(_ item: MenuBarItem) -> Bool {
        let title = item.tag.title
        let bundleID = item.tag.namespace.bundleIdentifier
        return !MenuBarSpacerManager.isSpacerTag(item.tag)
            && !title.hasPrefix(GroupFolders.autosavePrefix)
            && !(bundleID.map { LayoutItemAppDetails.isThawModule($0) } ?? false)
    }
}
