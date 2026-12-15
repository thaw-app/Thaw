//
//  WorkshopLive.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Which editor the Layout settings page shows: the section cards, or the workshop while the hidden
/// enableLayoutWorkshop flag is on.
nonisolated enum LayoutEditorChoice: Equatable {
    case bars
    case workshop

    @MainActor static var current: Self {
        Defaults.bool(forKey: .enableLayoutWorkshop) ? .workshop : .bars
    }
}

extension WorkshopModel.Environment {
    /// Reads and moves what the icon's pane does, and records each change on Layout's undo.
    static func live(appState: AppState) -> Self {
        Self(
            source: IconPane.live(appState: appState).source,
            items: { [weak appState] _ in
                appState.map(WorkshopLive.ownItems) ?? [:]
            },
            recordUndo: { [weak appState] forward, restoring in
                guard let appState else { return }
                LayoutBatchMoveUndo.register(forward: forward, restoring: restoring, appState: appState)
            },
            style: .current,
            rememberStyle: { $0.remember() }
        )
    }
}

enum WorkshopLive {
    /// Each app's own items, grouped as the pane groups its rows.
    static func ownItems(appState: AppState) -> [String: [MenuBarItem]] {
        let sections = LayoutBatchMoveExecutor.editorItems(appState: appState)
        var items = [String: [MenuBarItem]]()
        for section in MenuBarSectionName.allCases {
            for item in sections[section] ?? [] where !item.isControlItem || item.tag.matchesVisibleControlItem {
                items[IconPaneApp.key(for: item), default: []].append(item)
            }
        }
        return items
    }
}

/// The display whose menu bar the stage draws, and that bar's height.
struct WorkshopDisplay: Equatable {
    /// Below this, items' pictures would be cut off.
    static let shortestBar: CGFloat = 22

    let id: CGDirectDisplayID?
    let barHeight: CGFloat

    @MainActor static var current: Self {
        let screen = NSScreen.activeMenuBarScreenOrMain
        // Not the estimate, which logs on every read.
        let height = screen.map { $0.getMenuBarHeight() ?? $0.menuBarHeightFallback } ?? NSStatusBar.system.thickness
        return Self(id: screen?.displayID, barHeight: max(height, shortestBar))
    }
}
