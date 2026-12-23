//
//  IconPaneArrange.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// The moves the pane's app list asks for: a row's own action and context menu, a drag dropped on a list or a
/// row, a step along a list, and Space. Each target section is one LayoutBatchMove, the path Layout and
/// thaw://move-item take, so the pane moves nothing the Layout pane couldn't.
nonisolated enum IconPaneArrange {
    /// What a drag or an action on app takes: the whole selection, top to bottom, when app is in it.
    static func moving(with app: IconPaneApp, selection: LayoutSelection, in content: IconPaneContent) -> [IconPaneApp] {
        guard selection.contains(app.id) else { return [app] }
        return selected(selection, in: content)
    }

    /// The selected apps, top to bottom.
    static func selected(_ selection: LayoutSelection, in content: IconPaneContent) -> [IconPaneApp] {
        content.apps.filter { selection.contains($0.id) }
    }

    /// The sections send would take any of apps to: not one they're all in already, nor one they can't go to.
    static func destinations(of apps: [IconPaneApp], in content: IconPaneContent) -> [MenuBarSectionName] {
        content.sections.filter { section in apps.contains { $0.canGo(to: section) } }
    }

    /// Sends apps to section beside its divider, as Layout's checkbox does. Apps already there, or that can't go, stay.
    static func send(_ apps: [IconPaneApp], to section: MenuBarSectionName) -> IconPaneCommand? {
        command([move(apps.filter { $0.canGo(to: section) }, to: section, placement: LayoutItemVisibility.placement(for: section))])
    }

    /// The sections a row's context menu offers after its main target: the other enabled ones it can go to.
    static func otherTargets(of app: IconPaneApp, in content: IconPaneContent) -> [MenuBarSectionName] {
        content.sections.filter { $0 != app.mainTarget && app.canGo(to: $0) }
    }

    /// Space: each app to its main target, so a selection across lists swaps sides, as in Punkto.
    static func flip(_ apps: [IconPaneApp]) -> IconPaneCommand? {
        command(MenuBarSectionName.allCases.map { target in
            move(apps.filter { $0.mainTarget == target && $0.canGo(to: target) }, to: target, placement: LayoutItemVisibility.placement(for: target))
        })
    }

    /// A drop of the dragged app IDs into section: just before row, or at the list's end without one.
    /// Nil when none of them can land there, so the drag slides back.
    static func drop(_ ids: [String], before row: IconPaneApp?, in section: MenuBarSectionName, content: IconPaneContent) -> IconPaneCommand? {
        let dropped = Set(ids)
        let apps = content.apps.filter { dropped.contains($0.id) && ($0.section == section ? $0.canReorder : $0.canGo(to: section)) }
        let moving = Set(apps.flatMap(\.itemIDs))
        let order = content.snapshot.sections[section]?.map(\.id) ?? []
        guard let placement = row.map({ placement(before: $0, in: order, moving: moving) }) ?? .end else { return nil }
        return command([move(apps, to: section, placement: placement)])
    }

    /// Move Up and Down, or Left and Right among icons: app past its neighbour in its own list.
    static func nudge(_ app: IconPaneApp, by step: Int, in content: IconPaneContent) -> IconPaneCommand? {
        let rows = content.apps(in: app.section)
        guard app.canReorder, let index = rows.firstIndex(of: app), rows.indices.contains(index + step) else { return nil }
        let order = content.snapshot.sections[app.section]?.map(\.id) ?? []
        let moving = Set(app.itemIDs)
        let neighbour = rows[index + step]
        let placement = step < 0
            ? placement(before: neighbour, in: order, moving: moving)
            : order.filter { !moving.contains($0) }.last(where: neighbour.itemIDs.contains).map(LayoutBatchMove.Placement.after)
        return placement.flatMap { command([move([app], to: app.section, placement: $0)]) }
    }

    /// Right before row's first item, as a drop on a Layout row lands. Nil when row is among the moving items.
    private static func placement(before row: IconPaneApp, in order: [String], moving: Set<String>) -> LayoutBatchMove.Placement? {
        order.first { row.itemIDs.contains($0) && !moving.contains($0) }
            .flatMap { LayoutItemListPlacement.drop(moving, before: $0, in: order) }
    }

    private struct Move {
        let move: LayoutBatchMove
        let names: [String: String]
    }

    private static func move(_ apps: [IconPaneApp], to section: MenuBarSectionName, placement: LayoutBatchMove.Placement) -> Move? {
        guard !apps.isEmpty else { return nil }
        var names = [String: String]()
        // Two apps' items can share a group, which both rows carry; the move path takes each item once.
        var ids = [String]()
        for app in apps {
            for id in app.itemIDs where names[id] == nil {
                names[id] = app.name
                ids.append(id)
            }
        }
        return Move(move: LayoutBatchMove(itemIDs: ids, section: section, placement: placement), names: names)
    }

    private static func command(_ moves: [Move?]) -> IconPaneCommand? {
        let moves = moves.compactMap(\.self)
        guard !moves.isEmpty else { return nil }
        return .move(moves.map(\.move), names: moves.reduce(into: [:]) { $0.merge($1.names) { first, _ in first } })
    }
}
