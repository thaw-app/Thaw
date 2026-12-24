//
//  HiddenBarItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXCore

/// Out of sight macOS goes on drawing the items but their apps no longer list them, so only owners are known.
/// The items of one app come in the saved order, and their widths have to agree with what they were.
nonisolated enum HiddenBarItems {
    /// A readout gains or loses a digit or two.
    static let widthTolerance: CGFloat = 18

    /// `known` is one app's items in saved order. Nil when they can't be told apart for certain.
    static func located(_ known: [MenuBarItem], drawn: [MenuBarAgentWindow.Entry], app: pid_t) -> [MenuBarItem]? {
        let frames = drawn.filter { $0.ownerPID == app && !$0.isOverflowIndicator && $0.frame.width > 4 }.map(\.frame).sorted { $0.minX < $1.minX }
        guard !known.isEmpty, frames.count == known.count, !frames.contains(where: { $0.minX == frames[0].minX && $0 != frames[0] }) else { return nil }
        let pairs = Array(zip(known, frames))
        guard known.count == 1 || pairs.allSatisfy({ $0.bounds.width <= 4 || abs($0.bounds.width - $1.width) <= widthTolerance }) else { return nil }
        return pairs.map { item, frame in
            // The row the bar has when it shows, which is where its picture is cut from.
            MenuBarItem(
                tag: item.tag,
                windowID: item.windowID,
                ownerPID: item.ownerPID,
                sourcePID: item.sourcePID,
                bounds: CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height),
                title: item.title,
                isOnScreen: true
            )
        }
    }
}

extension MenuBarItemImageCache {
    /// `known` is every item from before the bar went: the item list shrinks to the few whose apps still answer.
    @MainActor
    func hiddenBarTargets(_ keys: Set<String>, known: [MenuBarItem], drawn: [MenuBarAgentWindow.Entry], appState: AppState) -> [MenuBarItem] {
        let controller = appState.menuBarManager.sectionController
        let saved = MenuBarSection.Name.allCases.flatMap { controller.sectionItemOrder[$0] ?? [] }.map(MenuBarItemTag.canonicalPersistentIdentifier)
        let place = Dictionary(saved.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let key = { (item: MenuBarItem) in MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier) }
        var seen = Set<String>()
        let items = known.filter { !$0.isControlItem && seen.insert(key($0)).inserted }
        let apps = Dictionary(grouping: items, by: \.tag.namespace).filter { $0.value.contains { keys.contains(key($0)) } }
        return apps.values.flatMap { app -> [MenuBarItem] in
            let ordered = app.sorted { (place[key($0)] ?? .max) < (place[key($1)] ?? .max) }
            // Such an item has no process yet, so the owner of what is drawn is matched by its name.
            let bundle = ordered[0].tag.namespace.bundleIdentifier
            guard let bundle, let pid = drawn.map(\.ownerPID).first(where: { NSRunningApplication(processIdentifier: $0)?.itemOwnerName == bundle }) else { return [] }
            guard let located = HiddenBarItems.located(ordered, drawn: drawn, app: pid) else {
                Self.diagLog.debug("hidden bar: \(bundle) has \(ordered.count) item(s) and \(drawn.count { $0.ownerPID == pid }) drawn, which can't be paired")
                return []
            }
            return located.filter { keys.contains(key($0)) }
        }
    }
}
