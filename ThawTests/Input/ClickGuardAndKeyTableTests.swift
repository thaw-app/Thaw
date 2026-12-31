//
//  ClickGuardAndKeyTableTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw
import ThawAXCore
import ThawUI

/// The show-on-click guard's swallow and disarm rules, without a live event tap.
@Suite("Show-on-click guard")
struct ShowOnClickGuardTests {
    @Test("A mouse-up always returns the guard to idle")
    func mouseUpResets() {
        for state in [HIDEventManager.GuardMouseUpState.idle, .swallowing, .swallowingThenDisarm] {
            #expect(HIDEventManager.nextGuardState(from: state, given: .mouseUp) == .idle)
        }
    }

    @Test("A swallowed mouse-down decides whether the guard disarms after its mouse-up")
    func swallowSignals() {
        #expect(HIDEventManager.nextGuardState(from: .idle, given: .swallow) == .swallowing)
        #expect(HIDEventManager.nextGuardState(from: .swallowing, given: .swallowThenDisarm) == .swallowingThenDisarm)
    }

    @Test("A disarm waits for a pending mouse-up but is immediate when idle")
    func disarmRequests() {
        #expect(HIDEventManager.nextGuardState(from: .idle, given: .disarmRequested) == .idle)
        #expect(HIDEventManager.nextGuardState(from: .swallowing, given: .disarmRequested) == .swallowingThenDisarm)
        #expect(HIDEventManager.nextGuardState(from: .swallowingThenDisarm, given: .disarmRequested) == .swallowingThenDisarm)
    }

    @Test("Only clicks inside the region and the double-click window are swallowed")
    func swallowRegion() {
        let region = CGRect(x: 100, y: 0, width: 50, height: 24)
        let inside = CGPoint(x: 120, y: 10)
        let outside = CGPoint(x: 10, y: 10)
        #expect(HIDEventManager.shouldSwallowClick(clickLocation: inside, guardRegion: region, withinDoubleClickWindow: true, nativeOverflowBounds: []))
        #expect(!HIDEventManager.shouldSwallowClick(clickLocation: outside, guardRegion: region, withinDoubleClickWindow: true, nativeOverflowBounds: []))
        #expect(!HIDEventManager.shouldSwallowClick(clickLocation: inside, guardRegion: region, withinDoubleClickWindow: false, nativeOverflowBounds: []))
    }

    @Test("Native overflow presses pass through even inside Thaw's protected region")
    func nativeOverflowPressPassesThrough() {
        let region = CGRect(x: 1650, y: 0, width: 112, height: 59)
        let chevron = CGRect(x: 1711, y: 1, width: 18, height: 53)

        #expect(!HIDEventManager.shouldSwallowClick(
            clickLocation: CGPoint(x: 1720, y: 28),
            guardRegion: region,
            withinDoubleClickWindow: true,
            nativeOverflowBounds: [chevron]
        ))
        #expect(HIDEventManager.shouldSwallowClick(
            clickLocation: CGPoint(x: 1700, y: 28),
            guardRegion: region,
            withinDoubleClickWindow: true,
            nativeOverflowBounds: [chevron]
        ))
    }

    @Test("The guard tap runs for Click, an armed double-click or a press it still holds", arguments: [
        (true, false, false, false, false),
        (true, true, false, false, true),
        (true, false, true, false, true),
        (false, true, true, false, false),
        (false, false, false, true, true),
    ])
    func guardTapRunsOnlyWhenNeeded(isEnabled: Bool, showOnClick: Bool, isGuarding: Bool, holdsPress: Bool, runs: Bool) {
        #expect(HIDEventManager.needsShowOnClickTap(
            isEnabled: isEnabled, showOnClick: showOnClick, isGuarding: isGuarding, holdsPress: holdsPress
        ) == runs)
    }

    @MainActor
    @Test("A failed guard cannot pair a second click on either display", .scratchDefaults)
    func failedClickGuardDiscardsPendingClick() {
        let manager = HIDEventManager()
        manager.beginMenuBarClickPairing(on: 1) { true }
        #expect(manager.pendingMenuBarClick?.displayID == 1)

        manager.beginMenuBarClickPairing(on: 2) { false }
        #expect(manager.pendingMenuBarClick == nil)
    }

    @Test("A click that closes Hidden starts a double-click only when Always Hidden is still to be shown", arguments: [
        (false, true, false, true),
        (true, true, false, false),
        (false, false, false, false),
        (false, true, true, false),
    ])
    func closingClickPairs(dismissedThawBar: Bool, isEnabled: Bool, isShown: Bool, pairs: Bool) {
        #expect(HIDEventManager.closingClickPairs(
            dismissedThawBar: dismissedThawBar, isAlwaysHiddenEnabled: isEnabled, isAlwaysHiddenShown: isShown
        ) == pairs)
    }

    @Test("A blank-space reveal waits for its own left-button release")
    func blankSpaceClickCompletesOnPairedRelease() throws {
        func event(_ type: CGEventType, number: Int64) throws -> CGEvent {
            let event = try #require(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: .left))
            event.setIntegerValueField(.mouseEventNumber, value: number)
            return event
        }
        #expect(!BlankMenuBarPress.completes(number: 42, with: try event(.leftMouseDown, number: 42)))
        #expect(!BlankMenuBarPress.completes(number: 42, with: try event(.leftMouseDragged, number: 42)))
        #expect(!BlankMenuBarPress.completes(number: 42, with: try event(.leftMouseUp, number: 43)))
        #expect(BlankMenuBarPress.completes(number: 42, with: try event(.leftMouseUp, number: 42)))
    }

    @Test("A plain click inside the native chevron activates it even if sent to the active app")
    func nativeOverflowClick() throws {
        let frame = CGRect(x: 1711, y: 1, width: 18, height: 53)
        let glyph = CGPoint(x: frame.midX, y: frame.midY)
        func click(target: pid_t, flags: CGEventFlags = []) throws -> NativeOverflowClick? {
            let press = try mouseEvent(.leftMouseDown, at: glyph, target: target)
            press.flags = flags
            return .init(display: 1, frame: frame, agentPID: 113, press: press, menuOwner: 907)
        }
        #expect(try click(target: 113)?.shouldActivate(at: glyph, managerEnabled: true) == true)
        var misrouted = try #require(try click(target: 907))
        #expect(misrouted.shouldActivate(at: glyph, managerEnabled: true))
        #expect(!misrouted.shouldActivate(at: CGPoint(x: frame.minX - 1, y: frame.midY), managerEnabled: true))
        let recorded = misrouted.gesture.recordDrag(try mouseEvent(.leftMouseDragged, at: glyph, target: 907))
        #expect(recorded)
        #expect(!misrouted.shouldActivate(at: glyph, managerEnabled: true))
        #expect(try click(target: 908) == nil)
        #expect(try click(target: 113, flags: .maskCommand) == nil)
    }

    enum OverflowCancellation {
        case releasedOutside, draggedBack, paused
    }

    @Test("A cancelled chevron gesture goes back to its original recipient, not the release target", arguments: [
        (target: 113, reason: OverflowCancellation.releasedOutside, owner: 908, agent: 113, moved: false, replays: true),
        (target: 907, reason: .draggedBack, owner: 907, agent: 113, moved: false, replays: true),
        (target: 907, reason: .releasedOutside, owner: 908, agent: 113, moved: false, replays: false),
        (target: 113, reason: .draggedBack, owner: 907, agent: 114, moved: false, replays: false),
        (target: 113, reason: .releasedOutside, owner: 907, agent: 113, moved: true, replays: false),
        (target: 113, reason: .paused, owner: 908, agent: 113, moved: false, replays: true),
        (target: 907, reason: .paused, owner: 907, agent: 113, moved: false, replays: true),
        (target: 907, reason: .paused, owner: 908, agent: 113, moved: false, replays: false),
        (target: 113, reason: .paused, owner: 907, agent: 113, moved: true, replays: false),
    ])
    func cancelledOverflowGesture(target: pid_t, reason: OverflowCancellation, owner: pid_t, agent: pid_t, moved: Bool, replays: Bool) throws {
        let frame = CGRect(x: 1711, y: 1, width: 18, height: 53)
        let inside = CGPoint(x: frame.midX, y: frame.midY)
        let outside = CGPoint(x: frame.maxX + 8, y: frame.midY)
        let down = try mouseEvent(.leftMouseDown, at: inside, target: target)
        let up = try mouseEvent(.leftMouseUp, at: reason == .releasedOutside ? outside : inside, target: 909)
        var click = try #require(NativeOverflowClick(display: 1, frame: frame, agentPID: 113, press: down, menuOwner: 907))
        var originals = [down]
        if reason == .draggedBack {
            let drag = try mouseEvent(.leftMouseDragged, at: outside, target: 909)
            let first = try mouseEvent(.leftMouseDragged, at: inside, target: target)
            let unrelated = try mouseEvent(.leftMouseDragged, at: inside, target: 909)
            unrelated.setIntegerValueField(.mouseEventNumber, value: 43)
            let acceptedFirst = click.gesture.recordDrag(first)
            let acceptedLatest = click.gesture.recordDrag(drag)
            let acceptedUnrelated = click.gesture.recordDrag(unrelated)
            #expect(acceptedFirst && acceptedLatest && !acceptedUnrelated)
            originals.append(drag)
        }
        originals.append(up)
        #expect(!click.shouldActivate(at: up.location, managerEnabled: reason != .paused))
        var posted: [(event: CGEvent, pid: pid_t)] = []
        click.replayIfNeeded(
            after: nil, release: up, currentAgentPID: agent, menuOwner: owner,
            placement: { point in
                #expect(point == inside)
                return (1, moved ? frame.offsetBy(dx: 20, dy: 0) : frame)
            },
            post: { posted.append(($0, $1)) }
        )
        guard replays else {
            #expect(posted.isEmpty)
            return
        }
        #expect(posted.map(\.event.type) == originals.map(\.type))
        for (copy, original) in zip(posted, originals) {
            #expect(copy.pid == target)
            #expect(copy.event.location == original.location)
            #expect(copy.event.timestamp == original.timestamp)
            #expect(copy.event.getIntegerValueField(.mouseEventNumber) == 42)
            #expect(MenuBarEventReplay.isReplay(copy.event))
            #expect(!MenuBarEventReplay.isReplay(original))
        }
    }

    @Test("An unrelated drag or release does not finish a captured chevron press")
    func overflowGesturePairing() throws {
        let frame = CGRect(x: 1711, y: 1, width: 18, height: 53)
        let point = CGPoint(x: frame.midX, y: frame.midY)
        let down = try mouseEvent(.leftMouseDown, at: point, target: 113)
        let click = try #require(NativeOverflowClick(display: 1, frame: frame, agentPID: 113, press: down, menuOwner: 907))
        for type in [CGEventType.leftMouseDragged, .leftMouseUp] {
            let event = try mouseEvent(type, at: point, target: 113)
            #expect(click.gesture.matches(event))
            event.setIntegerValueField(.mouseEventNumber, value: 43)
            #expect(!click.gesture.matches(event))
        }
    }

    @Test("Only an unreadable but still placed chevron gets the captured click pair", arguments: [
        (result: MenuBarAgentWindow.OverflowPressResult.lookupUnavailable, sameSeat: true, display: 1, agent: 113, replays: true),
        (result: .pressed, sameSeat: true, display: 1, agent: 113, replays: false),
        (result: .actionFailed(.cannotComplete), sameSeat: true, display: 1, agent: 113, replays: false),
        (result: .notAtPoint, sameSeat: true, display: 1, agent: 113, replays: false),
        (result: .lookupUnavailable, sameSeat: false, display: 1, agent: 113, replays: false),
        (result: .lookupUnavailable, sameSeat: true, display: 2, agent: 113, replays: false),
        (result: .lookupUnavailable, sameSeat: true, display: 1, agent: 114, replays: false),
    ])
    func nativeOverflowReplay(
        result: MenuBarAgentWindow.OverflowPressResult, sameSeat: Bool, display: CGDirectDisplayID, agent: pid_t, replays: Bool
    ) throws {
        let frame = CGRect(x: 1711, y: 1, width: 18, height: 53)
        let down = try mouseEvent(.leftMouseDown, at: CGPoint(x: 1715, y: 28), target: 907)
        let up = try mouseEvent(.leftMouseUp, at: CGPoint(x: 1720, y: 28), target: 907)
        let click = try #require(NativeOverflowClick(display: 1, frame: frame, agentPID: 113, press: down, menuOwner: 907))
        var posted: [(event: CGEvent, pid: pid_t)] = []
        click.replayIfNeeded(
            after: result, release: up, currentAgentPID: agent, menuOwner: 907,
            placement: { _ in (display, sameSeat ? frame : frame.offsetBy(dx: 7, dy: 0)) },
            post: { posted.append(($0, $1)) }
        )
        guard replays else {
            #expect(posted.isEmpty)
            return
        }
        #expect(posted.map(\.pid) == [113, 113])
        #expect(posted.map(\.event.type) == [.leftMouseDown, .leftMouseUp])
        for (replay, original) in zip(posted.map(\.event), [down, up]) {
            #expect(replay.location == original.location)
            #expect(replay.getIntegerValueField(.mouseEventNumber) == 42)
            #expect(MenuBarEventReplay.isReplay(replay))
            #expect(!MenuBarEventReplay.isReplay(original))
        }
    }

    @Test("Plain title clicks are recovered without intercepting native or already tracking menus")
    func applicationTitleRouting() throws {
        let frame = CGRect(x: 88, y: 0, width: 42, height: 56)
        let edge = CGPoint(x: frame.maxX - 1, y: frame.maxY - 1)
        let owner: pid_t = 907
        let agent: pid_t = 113
        let press = try mouseEvent(.leftMouseDown, at: edge, target: owner)
        let native = try mouseEvent(.leftMouseDown, at: edge, target: agent)
        let other = try mouseEvent(.leftMouseDown, at: edge, target: 114)
        func route(_ event: CGEvent, frame: CGRect?, tracking: Bool = false) -> NativeApplicationMenuClick? {
            NativeApplicationMenuClick(press: event, owner: owner, agentPID: agent, titleFrame: frame, isTrackingMenu: tracking)
        }
        #expect(route(press, frame: frame)?.needsRedirection == true)
        #expect(route(native, frame: frame)?.needsRedirection == false)
        #expect(route(press, frame: nil) == nil)
        #expect(route(native, frame: frame.offsetBy(dx: -4, dy: 0)) == nil)
        #expect(route(other, frame: frame) == nil)
        #expect(route(native, frame: frame, tracking: true) == nil)
        #expect(route(press, frame: frame, tracking: true) == nil)
        press.flags = .maskControl
        #expect(route(press, frame: frame) == nil)
    }

    @Test("A title click cannot open or replay to an app that lost the menu bar", arguments: [
        (target: 907, owner: 907, drag: false, outside: false, terminated: false, opens: true, replays: false),
        (target: 907, owner: 907, drag: true, outside: false, terminated: false, opens: false, replays: true),
        (target: 907, owner: 907, drag: false, outside: true, terminated: false, opens: false, replays: true),
        (target: 907, owner: 908, drag: false, outside: false, terminated: false, opens: false, replays: false),
        (target: 907, owner: 908, drag: true, outside: false, terminated: false, opens: false, replays: false),
        (target: 907, owner: 908, drag: false, outside: false, terminated: true, opens: false, replays: false),
        (target: 113, owner: 907, drag: true, outside: false, terminated: false, opens: false, replays: false),
        (target: 113, owner: 907, drag: false, outside: false, terminated: false, opens: true, replays: false),
    ])
    func recoveredApplicationTitleRelease(
        target: pid_t, owner: pid_t, drag: Bool, outside: Bool, terminated: Bool, opens: Bool, replays: Bool
    ) throws {
        let frame = CGRect(x: 88, y: 0, width: 42, height: 56)
        let point = CGPoint(x: frame.midX, y: frame.midY)
        let away = CGPoint(x: frame.maxX + 1, y: point.y)
        let down = try mouseEvent(.leftMouseDown, at: point, target: target)
        let up = try mouseEvent(.leftMouseUp, at: outside ? away : point, target: 909)
        var click = try #require(
            NativeApplicationMenuClick(press: down, owner: 907, agentPID: 113, titleFrame: frame, isTrackingMenu: false)
        )
        up.setIntegerValueField(.mouseEventNumber, value: 43)
        #expect(!click.gesture.matches(up))
        up.setIntegerValueField(.mouseEventNumber, value: 42)
        #expect(click.gesture.matches(up))
        if drag {
            let recorded = click.gesture.recordDrag(try mouseEvent(.leftMouseDragged, at: away, target: 909))
            #expect(recorded)
        }
        var posted: [(event: CGEvent, pid: pid_t)] = []
        let title = click.finish(
            release: up, currentOwner: owner, managerEnabled: true, ownerTerminated: terminated, post: { posted.append(($0, $1)) }
        )
        #expect((title?.owner == 907) == opens)
        guard replays else {
            #expect(posted.isEmpty)
            return
        }
        #expect(posted.map(\.event.type) == (drag ? [.leftMouseDown, .leftMouseDragged, .leftMouseUp] : [.leftMouseDown, .leftMouseUp]))
        #expect(posted.map(\.event.location) == (drag ? [point, away, up.location] : [point, up.location]))
        #expect(posted.allSatisfy { $0.pid == 907 && MenuBarEventReplay.isReplay($0.event) })
    }

    @Test("A title click intercepted before the manager turns off goes back to its app")
    func applicationTitleReleaseWhileOff() throws {
        let frame = CGRect(x: 88, y: 0, width: 42, height: 56)
        let point = CGPoint(x: frame.midX, y: frame.midY)
        let down = try mouseEvent(.leftMouseDown, at: point, target: 907)
        let up = try mouseEvent(.leftMouseUp, at: point, target: 909)
        let click = try #require(
            NativeApplicationMenuClick(press: down, owner: 907, agentPID: 113, titleFrame: frame, isTrackingMenu: false)
        )
        var posted: [(event: CGEvent, pid: pid_t)] = []
        let title = click.finish(
            release: up, currentOwner: 907, managerEnabled: false, ownerTerminated: false, post: { posted.append(($0, $1)) }
        )
        #expect(title == nil)
        #expect(posted.map(\.event.type) == [.leftMouseDown, .leftMouseUp])
        #expect(posted.allSatisfy { $0.pid == 907 && MenuBarEventReplay.isReplay($0.event) })
    }

    @Test("A replacement app at the same position never receives a pending title click")
    func applicationTitleSwitch() {
        let frame = CGRect(x: 43, y: 0, width: 45, height: 56)
        let point = CGPoint(x: 62, y: 28)
        let title = NativeApplicationMenuClick.Title(owner: 907, frame: frame, pressLocation: point)
        #expect(!title.matches(frame, ownerAtPoint: 908, release: point))
        #expect(!title.matches(frame, ownerAtPoint: nil, release: point))
        #expect(title.matches(frame, ownerAtPoint: 907, release: point))
    }

    @Test("A live title may round its edges but cannot move away from either half of the click")
    func applicationTitleRounding() throws {
        let frame = CGRect(x: 88, y: 0, width: 42, height: 56)
        let down = try mouseEvent(.leftMouseDown, at: CGPoint(x: 88.5, y: 10), target: 907)
        let title = try #require(
            NativeApplicationMenuClick(press: down, owner: 907, agentPID: 113, titleFrame: frame, isTrackingMenu: false)
        ).title
        let release = CGPoint(x: 129.5, y: 10)
        #expect(title.matches(CGRect(x: 88.25, y: 0.5, width: 42.5, height: 55), ownerAtPoint: 907, release: release))
        #expect(!title.matches(frame.offsetBy(dx: 1, dy: 0), ownerAtPoint: 907, release: release))
        #expect(!title.matches(frame.offsetBy(dx: -1, dy: 0), ownerAtPoint: 907, release: release))
        #expect(!title.matches(frame.offsetBy(dx: 0, dy: 2), ownerAtPoint: 907, release: release))
        #expect(!title.matches(CGRect(x: 88, y: 0, width: 45, height: 56), ownerAtPoint: 907, release: release))
        #expect(!title.matches(nil, ownerAtPoint: 907, release: release))
    }

    @Test("The application menu region includes the Apple menu edge and title seams, but ends at Help")
    func applicationMenuTitleStrip() throws {
        let bar = CGRect(x: 20, y: 100, width: 200, height: 56)
        let titles = [
            CGRect(x: 30, y: 100, width: 34, height: 56),
            CGRect(x: 70, y: 100, width: 42, height: 56),
            CGRect(x: 20, y: 260, width: 400, height: 56),
        ]
        let region = try #require(HIDEventManager.applicationMenuClickRegion(frames: titles, bar: bar))
        #expect(region.contains(CGPoint(x: 21, y: 154)))
        #expect(region.contains(CGPoint(x: 67, y: 101)))
        #expect(!region.contains(CGPoint(x: 113, y: 101)))
        #expect(!region.contains(CGPoint(x: 60, y: 157)))
    }

    private func mouseEvent(_ type: CGEventType, at point: CGPoint, target: pid_t) throws -> CGEvent {
        let event = try #require(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left))
        event.flags = []
        event.setTargetPID(target)
        event.setIntegerValueField(.mouseEventNumber, value: 42)
        return event
    }

    @MainActor
    @Test("A slow double-click speed in macOS does not stretch the wait for a second click on empty menu bar space")
    func pairingWindowIsCapped() {
        #expect(HIDEventManager.menuBarClickPairingWindow(systemInterval: 5) == .seconds(0.5))
        #expect(HIDEventManager.menuBarClickPairingWindow(systemInterval: 0.25) == .seconds(0.25))
    }
}

/// The table of named keys.
@Suite("Key code table")
struct KeyCodeTableTests {
    private static let namedKeys: [KeyCode] = [.a, .b, .c, .d, .e, .f, .g, .h, .i, .j, .k, .l, .m, .n, .o, .p, .q, .r, .s, .t, .u, .v, .w, .x, .y, .z, .zero, .one, .two, .three, .four, .five, .six, .seven, .eight, .nine, .grave, .minus, .equal, .leftBracket, .rightBracket, .backslash, .semicolon, .quote, .comma, .period, .slash, .space, .tab, .returnKey, .delete, .forwardDelete, .escape, .help, .home, .end, .pageUp, .pageDown, .leftArrow, .rightArrow, .upArrow, .downArrow, .f1, .f2, .f3, .f4, .f5, .f6, .f7, .f8, .f9, .f10, .f11, .f12, .f13, .f14, .f15, .f16, .f17, .f18, .f19, .f20, .capsLock, .function, .control, .rightControl, .option, .rightOption, .shift, .rightShift, .command, .rightCommand, .keypad0, .keypad1, .keypad2, .keypad3, .keypad4, .keypad5, .keypad6, .keypad7, .keypad8, .keypad9, .keypadDecimal, .keypadPlus, .keypadMinus, .keypadMultiply, .keypadDivide, .keypadEquals, .keypadClear, .keypadEnter, .volumeUp, .volumeDown, .mute]

    @Test("Every named key has its own valid code")
    func distinctValidCodes() {
        #expect(!Self.namedKeys.contains { !$0.isValid })
        #expect(Set(Self.namedKeys).count == Self.namedKeys.count)
    }

    @Test("Named keys use the platform's virtual key codes")
    func platformCodes() {
        #expect(KeyCode.a.rawValue == 0)
        #expect(KeyCode.space.rawValue == 49)
        #expect(KeyCode.escape.rawValue == 53)
        #expect(KeyCode.f1.rawValue == 122)
    }
}

/// System-reserved combinations, read from the system's symbolic hotkeys without changing them.
@MainActor
@Suite("System-reserved key combinations")
struct SystemReservedCombinationTests {
    @Test("Every modifier on F20 is a combination the system leaves free")
    func unusedKeyIsFree() {
        #expect(!KeyCombination(key: .f20, modifiers: [.control, .option, .shift, .command]).isSystemReserved)
    }
}
