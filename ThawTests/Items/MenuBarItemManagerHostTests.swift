//
//  MenuBarItemManagerHostTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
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

        appState.hidEventManager.isDraggingMenuBarItem = true
        #expect(host.isUserDraggingItem())

        host.noteManualSectionChange()
        #expect(appState.layoutFeedback.refusal != nil)

        #expect(await host.itemsRenderingBlank([], 0).isEmpty)
    }

    @Test("Before hiding starts, the app's host reports no Native hiding and refuses no assignment")
    func appHostBeforeHidingStarts() throws {
        let appState = AppState()
        let host = appState.makeItemManagerHost()
        let setSection = try #require(host.setSection)

        // The host holds the app weakly; without an owner it would answer for an app that is gone.
        withExtendedLifetime(appState) {
            #expect(setSection(.hidden, []) == nil)
            #expect(!host.isNativeHidingActive())
            #expect(host.nativeHiddenBundleIDs().isEmpty)
            #expect(host.appsSwitchedOnForReveal().isEmpty)
        }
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

    @Test("A new item joins its app's other items only through a host that assigns sections")
    func joiningSiblingsNeedsAnAssigningHost() {
        let manager = MenuBarItemManager()
        let siblingSection: MenuBarSection.Name = manager.effectiveNewItemsSection == .hidden ? .alwaysHidden : .hidden
        let items = ["A", "B"].enumerated().map { index, title in
            MenuBarItem(
                tag: MenuBarItemTag(namespace: .string("com.example.app"), title: title, instanceIndex: 0),
                windowID: CGWindowID(index + 1),
                ownerPID: 100,
                sourcePID: 200,
                bounds: CGRect(x: 10 + 30 * index, y: 3, width: 24, height: 24),
                title: title,
                isOnScreen: true
            )
        }
        let controller = RecordingSectionController()
        controller.authoredSections[items[0].uniqueIdentifier] = siblingSection
        manager.host.sectionController = { controller }

        #expect(!manager.joinAppSiblings(items[1], among: items))

        var assigned = [MenuBarSection.Name]()
        manager.host.setSection = { section, _ in
            assigned.append(section)
            return nil
        }
        #expect(manager.joinAppSiblings(items[1], among: items))
        #expect(assigned == [siblingSection])
    }
}
