//
//  SeamModuleItemHiding.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Seam: Thaw also hides the single items of its Widgets module. Punkto has no modules, so the engine's answer is complete.
@MainActor
extension MenuBarSectionControlling {
    var concealedIdentifiers: Set<String> {
        effectivelyConcealedIdentifiers
    }

    func revealItemForAWhile(_ identifier: String) {
        revealItemTemporarily(identifier)
    }
}
