//
//  MousePressTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

private func press(_ type: NSEvent.EventType = .leftMouseDown, at timestamp: TimeInterval) -> MousePress {
    MousePress(type: type, timestamp: timestamp)
}

@Suite("Mouse press identity")
struct MousePressTests {
    @Test("The same event seen twice is one press")
    func sameTimestamp() {
        #expect(press(at: 100).isSamePress(as: press(at: 100)))
    }

    @Test("A sighting that drifted a few milliseconds is still one press")
    func smallDrift() {
        #expect(press(at: 100.005).isSamePress(as: press(at: 100)))
        #expect(press(at: 100).isSamePress(as: press(at: 100.005)))
    }

    @Test("A deliberate double-click stays two presses, even a very fast one")
    func deliberateDoubleClick() {
        #expect(!press(at: 100.06).isSamePress(as: press(at: 100)))
        #expect(!press(at: 100.5).isSamePress(as: press(at: 100)))
    }

    @Test("Sameness ends at the tolerance")
    func toleranceBoundary() {
        #expect(!press(at: 100 + MousePress.sameness * 1.5).isSamePress(as: press(at: 100)))
        #expect(press(at: 100 + MousePress.sameness / 2).isSamePress(as: press(at: 100)))
    }

    @Test("With nothing to compare, a press is new")
    func noEarlierPress() {
        #expect(!press(at: 100).isSamePress(as: nil))
    }

    @Test("A left and a right press at the same moment are different presses")
    func differentButtons() {
        #expect(!press(.rightMouseDown, at: 100).isSamePress(as: press(.leftMouseDown, at: 100)))
    }
}

@Suite("Foreign owner of a press")
struct ForeignPressOwnerTests {
    private func isForeign(_ pid: pid_t, bundle: String? = "com.example.island", windowServer: Bool = false) -> Bool {
        MenuBarAXQueries.isForeignOwner(pid: pid, bundleIdentifier: bundle, isWindowServer: windowServer, ownPID: 100)
    }

    @Test("Another app's window over the bar is foreign; Thaw's and the menu bar's own are not")
    func owners() {
        #expect(isForeign(200))
        #expect(isForeign(200, bundle: nil), "a bare executable draws an overlay too")
        #expect(!isForeign(100), "Thaw itself")
        #expect(!isForeign(0))
        #expect(!isForeign(200, bundle: SharedConstants.menuBarHostingBundleID))
        #expect(!isForeign(200, bundle: "com.apple.systemuiserver"))
        #expect(!isForeign(200, bundle: nil, windowServer: true), "empty menu bar space")
    }

    @Test("A window that does not exist is nobody's")
    func missingWindow() {
        #expect(!MenuBarAXQueries.isForeignWindow(CGWindowID.max))
    }

    @Test("The Window Server's window, which a press on empty menu bar space names, is not foreign")
    func windowServerWindow() {
        func window(ownedBy name: String) -> WindowInfo {
            WindowInfo(windowID: 6, ownerPID: 999_999, bounds: CGRect(x: 0, y: 0, width: 2560, height: 30), layer: 24, ownerName: name)
        }
        #expect(!MenuBarAXQueries.isForeignWindow(window(ownedBy: "Window Server")))
        #expect(MenuBarAXQueries.isForeignWindow(window(ownedBy: "Island")))
        // The real one, where the test host has a window server to ask.
        for live in WindowInfo.createWindows(option: .onScreen) where live.isWindowServerWindow {
            #expect(!MenuBarAXQueries.isForeignWindow(live.windowID))
            #expect(!MenuBarAXQueries.isForeignOwner(pid: live.ownerPID), "its process is recognised without the window")
        }
    }

    @MainActor
    @Test("The ledger names the window of the press being handled, when the press has one")
    func pressWindow() {
        let ledger = MousePressLedger()
        #expect(ledger.currentPressWindow == nil)
        _ = ledger.admit(MousePress(type: .leftMouseDown, timestamp: 100, windowNumber: 6940))
        #expect(ledger.currentPressWindow == 6940)
        _ = ledger.admit(MousePress(type: .leftMouseDown, timestamp: 200))
        #expect(ledger.currentPressWindow == nil)
    }
}

/// Calls follow the order the monitors see a press: outside-click first, then show-on-click.
@Suite("Mouse press ledger")
@MainActor
struct MousePressLedgerTests {
    @Test("A repeat sighting is refused, however late it is handled")
    func repeatIsRefused() {
        let ledger = MousePressLedger()
        #expect(ledger.admit(press(at: 100)))
        #expect(!ledger.admit(press(at: 100)))
    }

    @Test("Both clicks of a double-click are admitted")
    func doubleClickIsAdmitted() {
        let ledger = MousePressLedger()
        #expect(ledger.admit(press(at: 100)))
        #expect(ledger.admit(press(at: 100.25)))
    }

    @Test("A press that closed the bar counts as having done so when show-on-click handles it")
    func dismissingPressDoesNotReopen() {
        let ledger = MousePressLedger()
        ledger.noteDismissal(by: press(at: 200))
        #expect(ledger.admit(press(at: 200)))
        #expect(ledger.currentPressDismissedBar)
    }

    @Test("The next press after a dismissal may open the bar again")
    func nextPressMayReopen() {
        let ledger = MousePressLedger()
        ledger.noteDismissal(by: press(at: 200))
        _ = ledger.admit(press(at: 200))
        #expect(ledger.admit(press(at: 200.6)))
        #expect(!ledger.currentPressDismissedBar)
    }

    @Test("A press with no dismissal behind it may open the bar")
    func noDismissal() {
        let ledger = MousePressLedger()
        #expect(!ledger.currentPressDismissedBar)
        _ = ledger.admit(press(at: 300))
        #expect(!ledger.currentPressDismissedBar)
    }

    @Test("The press that closed Search counts as having done so until the next press, and only for Search")
    func searchClosingPress() {
        let ledger = MousePressLedger()
        #expect(!ledger.currentPressClosedSearch)
        ledger.noteSearchClosed(by: press(at: 500))
        _ = ledger.admit(press(at: 500))
        #expect(ledger.currentPressClosedSearch)
        #expect(!ledger.currentPressDismissedBar)
        _ = ledger.admit(press(at: 500.6))
        #expect(!ledger.currentPressClosedSearch)
    }

    @Test("A right-click that closed the bar says nothing about a left click")
    func rightClickDismissal() {
        let ledger = MousePressLedger()
        ledger.noteDismissal(by: press(.rightMouseDown, at: 400))
        _ = ledger.admit(press(.leftMouseDown, at: 400))
        #expect(!ledger.currentPressDismissedBar)
    }
}
