//
//  CoveredBarOpeningTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import Testing
@testable import Thaw
@testable import ThawBar

/// Opens the real panel through Thaw's own host, whose calls arrive before the panel has taken the section.
@MainActor
@Suite("What the covered bar hears of the Thaw Bar", .serialized, .scratchDefaults)
struct CoveredBarOpeningTests {
    @Test("It learns the section or folder on the first open, on a switch without a close, and that the bar closed")
    func sections() throws {
        let screen = try #require(NSScreen.main)
        let appState = AppState()
        let panel = ThawBarPanel()
        panel.performSetup(
            with: appState,
            displayInvalidations: Empty<Void, Never>(completeImmediately: false),
            displaySettlements: Empty<EnvironmentChange, Never>(completeImmediately: false)
        )
        defer { panel.close() }
        #expect(appState.itemManager.coveredBar == nil)
        panel.show(section: .hidden, on: screen)
        let covered = try #require(appState.itemManager.coveredBar)
        #expect(covered.contents == .init(section: .hidden))
        panel.show(section: .alwaysHidden, on: screen)
        #expect(covered.contents == .init(section: .alwaysHidden))
        panel.close()
        #expect(covered.contents == nil)
        panel.show(section: .hidden, on: screen, presentation: .folder, folderMembers: ["com.example.one:a"])
        #expect(covered.contents == .init(folder: ["com.example.one:a"]))
        #expect(covered.closedFolder == nil)
        panel.close()
        #expect(covered.contents == nil)
        #expect(covered.closedFolder == ["com.example.one:a"])
        // A folder's icon reached with the keyboard takes the panel over without closing it.
        panel.show(section: .hidden, on: screen)
        #expect(covered.contents == .init(section: .hidden))
        panel.show(section: .hidden, on: screen, presentation: .folder, folderMembers: ["com.example.one:a"])
        #expect(covered.contents == .init(folder: ["com.example.one:a"]))
        panel.show(section: .hidden, on: screen)
        #expect(covered.contents == .init(section: .hidden))
    }

    @Test("Another item of an app already shown takes over without the app being hidden in between")
    func takesOver() {
        let controller = RecordingSectionController()
        CoveredBar.show("istat:cpu", insteadOf: "istat:sensors", controller: controller)
        #expect(controller.temporarySteps == ["+istat:cpu", "-istat:sensors"])
        CoveredBar.show("istat:cpu", insteadOf: "istat:cpu", controller: controller)
        #expect(controller.temporarySteps.count == 2)
    }

    @Test("Closing goes on safely when the app state it works on goes away meanwhile")
    func outlivesAppState() async throws {
        var appState: AppState? = AppState()
        let covered = try CoveredBar(appState: #require(appState))
        covered.thawBarDidShow(.init(section: .hidden))
        covered.thawBarDidClose()
        await Task.yield()
        appState = nil
        await covered.task?.value
        #expect(covered.contents == nil)
        #expect(covered.cover == nil)
    }

    @Test("A right press on the still's icon opens the menu on release, without waiting for the bar or losing it to the next press")
    func iconMenu() async throws {
        let appState = AppState()
        let covered = CoveredBar(appState: appState)
        let icon = try #require(appState.menuBarManager.section(withName: .visible)?.controlItem)
        let drawn = CGRect(x: 1684, y: 3, width: 35, height: 24)
        let frame = try #require(NSScreen.cocoaRect(fromCG: drawn))
        let events = appState.hidEventManager
        var opened = [CGPoint]()

        covered.openMenu(of: icon, drawnAt: drawn)
        covered.openMenu(of: icon, drawnAt: drawn)
        events.flushPendingControlItemContextMenu(releasedAt: frame.center) { opened.append($1) }
        #expect(opened == [frame.center])

        // The bar going back in place afterward opens nothing more.
        await covered.task?.value
        events.flushPendingControlItemContextMenu(releasedAt: frame.center) { opened.append($1) }
        #expect(opened.count == 1)
        #expect(events.pendingControlItemContextMenu == nil)

        // A release away from the drawn icon was a drag.
        covered.openMenu(of: icon, drawnAt: drawn)
        events.flushPendingControlItemContextMenu(releasedAt: CGPoint(x: frame.minX - 200, y: frame.midY)) { opened.append($1) }
        #expect(opened.count == 1)
        #expect(events.pendingControlItemContextMenu == nil)
        await covered.task?.value
    }
}
