//
//  MenuBarItemManagerHostTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Item manager host")
struct MenuBarItemManagerHostTests {
    @Test("The structural pass sees a revealed section through the host, with no app state")
    func revealedSectionComesFromTheHost() {
        let manager = MenuBarItemManager()
        #expect(manager.sectionController == nil)
        #expect(!manager.structuralNormalizationSituation().sectionRevealed)

        let controller = RecordingSectionController()
        controller.revealedSection = .hidden
        manager.host.sectionController = { controller }

        #expect(manager.structuralNormalizationSituation().sectionRevealed)
    }

    @Test("Once connected, the item manager follows the menu bar manager when it swaps its controller")
    func connectedManagerFollowsTheControllerSwap() {
        let appState = AppState()
        appState.installItemManagerHost()
        let controller = RecordingSectionController()

        appState.menuBarManager.sectionController = controller

        #expect(appState.itemManager.sectionController === controller)
    }
}
