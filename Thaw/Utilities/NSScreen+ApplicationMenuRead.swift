//
//  NSScreen+ApplicationMenuRead.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawAXCore
import ThawAXProvider

/// Reads of the displayed app's menus that leave the main thread free while the app answers. The helper process
/// makes them, so Thaw's own menus can be read this way too. Without a helper they fall back to the main thread.
extension NSScreen {
    typealias ApplicationMenuReader = (CGPoint, pid_t?) async -> MenuBarAXQueries.DisplayedMenuBar

    /// getApplicationMenuFrame(bypassCache: true), read by the helper.
    func readApplicationMenuFrame(with read: ApplicationMenuReader = MenuBarAXQueries.displayedMenuBar) async -> CGRect? {
        let main = NSScreen.main
        let isMainScreen = main.map { self == $0 } ?? true
        let owner = isMainScreen ? Self.menuBarOwnerPID : nil
        switch await read(applicationMenuPoint, owner) {
        case .noHelper:
            return getApplicationMenuFrame(bypassCache: true)
        case let .children(children):
            if let menus = AXMenuBarChild.menuFrame(of: children, displayMinX: frame.minX) { return menus }
        case .unreadable:
            break
        }
        // Accessibility often reports nothing for a second display, which shows menus of the same width.
        guard !isMainScreen, let main, !Task.isCancelled, let menus = await main.readApplicationMenuFrame(with: read) else { return nil }
        return CGRect(x: frame.minX, y: menus.minY, width: menus.width, height: menus.height)
    }

    /// applicationMenuTitles(), read by the helper.
    func readApplicationMenuTitles(with read: ApplicationMenuReader = MenuBarAXQueries.displayedMenuBar) async -> [MenuBarTitleFrame] {
        switch await read(applicationMenuPoint, Self.menuBarOwnerPID) {
        case .noHelper: applicationMenuTitles()
        case let .children(children): AXMenuBarChild.titles(among: children)
        case .unreadable: []
        }
    }

    private static var menuBarOwnerPID: pid_t? {
        NSWorkspace.shared.menuBarOwningApplication?.processIdentifier
    }
}

nonisolated extension AXMenuBarChild {
    /// The enabled titles' frames joined, moved to where the display starts: Accessibility may report them in the
    /// display's own coordinates.
    static func menuFrame(of children: [AXMenuBarChild], displayMinX: CGFloat) -> CGRect? {
        let union = children.reduce(into: CGRect.null) { union, child in
            if child.isTitle, child.isEnabled, let frame = child.frame { union = union.union(frame) }
        }
        guard !union.isNull, union.width > 0 else { return nil }
        return CGRect(x: displayMinX, y: union.minY, width: union.width, height: union.height)
    }

    /// The titles in order. Empty when a child didn't answer, since it may have been the Apple menu.
    static func titles(among children: [AXMenuBarChild]) -> [MenuBarTitleFrame] {
        var titles: [MenuBarTitleFrame] = []
        for child in children {
            guard child.role != nil else { return [] }
            guard child.isTitle else { continue }
            guard let frame = child.frame else { return [] }
            titles.append(MenuBarTitleFrame(role: child.role, frame: frame))
        }
        return titles
    }
}
