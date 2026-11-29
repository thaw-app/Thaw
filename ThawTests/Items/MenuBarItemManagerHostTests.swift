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

    @Test("A drag the host reports reads as the user arranging the bar")
    func hostDragHoldsTheManager() {
        let manager = MenuBarItemManager()
        #expect(!manager.isUserArrangingMenuBar)

        manager.host.isUserDraggingItem = { true }

        #expect(manager.isUserArrangingMenuBar)
        #expect(manager.structuralNormalizationSituation().userDragging)
    }

    @Test("The app's host answers from the app's own state")
    func appHostReadsTheApp() async {
        let appState = AppState()
        let host = appState.makeItemManagerHost()

        #expect(!host.isUserDraggingItem())
        #expect(!host.ownsWindow(0))

        host.noteManualSectionChange()
        #expect(appState.layoutFeedback.refusal != nil)

        #expect(await host.itemsRenderingBlank([], 0).isEmpty)
    }

    @Test("Before hiding starts, the app's host reports no Native hiding and refuses no assignment")
    func appHostBeforeHidingStarts() {
        let host = AppState().makeItemManagerHost()

        #expect(host.setSection(.hidden, []) == nil)
        #expect(!host.isNativeHidingActive())
        #expect(host.nativeHiddenBundleIDs().isEmpty)
        #expect(host.appsSwitchedOnForReveal().isEmpty)
    }

    @Test("The app's host hands over the groups the user made", .scratchDefaults)
    func appHostHandsOverGroups() throws {
        let appState = AppState()
        let host = appState.makeItemManagerHost()

        let duo = try #require(appState.itemGroupManager.createGroup(
            name: "Duo",
            items: [ItemsFixture.item("Alpha"), ItemsFixture.item("Beta")]
        ))

        #expect(host.groupSet().groups.map(\.id) == [duo.id])
    }
}
