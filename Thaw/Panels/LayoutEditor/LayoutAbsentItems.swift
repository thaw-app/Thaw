//
//  LayoutAbsentItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

nonisolated enum LayoutAbsentItems {
    /// Just under the cache's divider stand-ins.
    static let standInWindowID: CGWindowID = 0x7FFF_FEFF

    /// Nil when the identifier names no item.
    static func standIn(for identifier: String) -> MenuBarItem? {
        guard let (namespace, title) = MenuBarItemTag.persistentIdentifierParts(identifier),
              !namespace.isEmpty, !title.isEmpty
        else { return nil }
        return MenuBarItem(
            tag: MenuBarItemTag(namespace: .string(namespace), title: title),
            windowID: standInWindowID,
            ownerPID: 0,
            sourcePID: nil,
            bounds: .zero,
            title: title,
            isOnScreen: false
        )
    }
}
