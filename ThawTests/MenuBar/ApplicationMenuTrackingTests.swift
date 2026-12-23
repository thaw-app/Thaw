//
//  ApplicationMenuTrackingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// Which of Thaw's menus are closed once it gives the menu bar back.
@MainActor
@Suite("Application menu tracking")
struct ApplicationMenuTrackingTests {
    /// Thaw's menu bar menus, its policy, and what was closed.
    @MainActor
    private final class Menus {
        let main = NSMenu()
        let apple = NSMenu()
        let center = NotificationCenter()
        var isAccessory = true
        var closed: [NSMenu] = []
        /// What waits for the menu that just opened.
        var pending: [@MainActor () -> Void] = []

        init() {
            let item = NSMenuItem()
            item.submenu = apple
            main.addItem(item)
        }

        func tracking() -> ApplicationMenuTracking {
            ApplicationMenuTracking(
                environment: .init(
                    mainMenu: { self.main },
                    isAccessory: { self.isAccessory },
                    cancel: { self.closed.append($0) },
                    afterOpening: { self.pending.append($0) }
                ),
                center: center
            )
        }

        func open(_ menu: NSMenu) {
            center.post(name: NSMenu.didBeginTrackingNotification, object: menu)
        }

        func settle() {
            pending.forEach { $0() }
            pending = []
        }
    }

    @Test("An app menu that opens after Thaw gave the bar back is closed", arguments: [true, false])
    func lateMenuIsClosed(opensMainMenu: Bool) {
        let menus = Menus()
        let tracking = menus.tracking()
        menus.open(opensMainMenu ? menus.main : menus.apple)
        #expect(menus.closed.isEmpty, "a menu can only be closed once it is open")
        menus.settle()
        #expect(menus.closed == [menus.main])
        withExtendedLifetime(tracking) {}
    }

    @Test("Another menu, or an app menu while Thaw has the bar, stays open")
    func otherMenusStayOpen() {
        let menus = Menus()
        let tracking = menus.tracking()
        menus.open(NSMenu())
        menus.settle()
        menus.isAccessory = false
        menus.open(menus.main)
        menus.settle()
        #expect(menus.closed.isEmpty)
        withExtendedLifetime(tracking) {}
    }

    @Test("A menu stays open when Thaw takes the bar again before it is closed")
    func takingTheBarAgainKeepsTheMenu() {
        let menus = Menus()
        let tracking = menus.tracking()
        menus.open(menus.main)
        menus.isAccessory = false
        menus.settle()
        #expect(menus.closed.isEmpty)
        withExtendedLifetime(tracking) {}
    }

    @Test("Giving the bar back closes an open app menu")
    func closeCancelsTheMainMenu() {
        let menus = Menus()
        menus.tracking().close()
        #expect(menus.closed == [menus.main])
    }

    @Test("The live hook runs while a menu's own loop is running")
    func liveHookRunsDuringTracking() {
        var ran = false
        ApplicationMenuTracking.Environment().afterOpening { ran = true }
        let deadline = Date(timeIntervalSinceNow: 5)
        while !ran, Date.now < deadline {
            RunLoop.main.run(mode: .eventTracking, before: Date(timeIntervalSinceNow: 0.05))
        }
        #expect(ran)
    }
}
