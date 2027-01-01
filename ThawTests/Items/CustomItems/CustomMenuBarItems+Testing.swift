//
//  CustomMenuBarItems+Testing.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import Thaw

extension CustomMenuBarItems {
    /// Adds an item and puts it in the menu bar; nil when that has no room.
    @discardableResult
    func add() -> CustomMenuBarItem? {
        let item = CustomMenuBarItem(name: "New Item", actions: [CustomItemAction(kind: .app)])
        apply(.addItem(item, newGroup: UUID()))
        apply(.setInMenuBar(item.id, true))
        return list.item(item.id).flatMap { $0.slot == nil ? nil : $0 }
    }

    func update(_ item: CustomMenuBarItem) {
        apply(.updateItem(item))
    }

    func remove(id: UUID) {
        apply(.removeItem(id))
    }
}
