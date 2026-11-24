//
//  MenuBarItemManager+DrawnStoreMovePeers.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import ThawAXProvider

extension MenuBarItemManager {
    /// The peers a single-item store write may place item among. An app macOS has hidden is not drawn, yet with
    /// Native hiding it reports a position among the shown items, so MenuBarAgent's window says what is drawn.
    /// Read right before each write, since a wait in between can last seconds; the read is one process and a few milliseconds.
    func drawnStoreMovePeers(among peers: [MenuBarItem], moving item: MenuBarItem, target: MenuBarItem) async throws -> [MenuBarItem] {
        let drawnOwners = await MenuBarItemAXProvider.drawnBarConcurrent().map { Set($0.map(\.ownerPID)) }
        try Task.checkCancellation()
        let sectionController = appState?.menuBarManager.sectionController
        return StoreMovePeers.drawn(
            among: peers,
            moving: item,
            target: target,
            drawnOwners: drawnOwners,
            revealed: sectionController?.revealedSection,
            section: { sectionController?.section(for: $0) ?? .visible }
        )
    }
}
