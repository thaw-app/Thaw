//
//  PunktoClockBridgeTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
@testable import PunktoEngine
import Testing

/// Which presses the Clock bridge holds back. Only presses are sent in: a release would replay a
/// real click.
@MainActor
struct PunktoClockBridgeTests {
    private nonisolated static let clock = MenuBarItem(
        tag: MenuBarItemTag(namespace: .menuBarAgent, title: "Clock", instanceIndex: 0),
        windowID: 1,
        ownerPID: 100,
        sourcePID: 100,
        bounds: CGRect(x: 1370, y: 0, width: 100, height: 40),
        title: "Clock",
        isOnScreen: true
    )
    private nonisolated static let onClock = CGPoint(x: 1420, y: 20)

    private final class Lifts {
        var made = 0
    }

    private func bridge(allowed: Bool = true, held: Bool = true, visible: Bool = true, lifts: Lifts = Lifts()) -> PunktoClockBridge {
        PunktoClockBridge(
            restriction: .init(
                isHeld: { held },
                isVisible: { _ in visible },
                lift: {
                    lifts.made += 1
                    return true
                },
                restore: {}
            ),
            items: { [Self.clock] },
            isAllowed: { allowed },
            bands: { [CGRect(x: 0, y: 0, width: 1470, height: 40)] },
            panelPresenting: { false }
        )
    }

    private func press(at point: CGPoint) throws -> CGEvent {
        try #require(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left))
    }

    @Test("A press on the Clock while Full holds the restriction is held back and lifts it")
    func clockPressIsHeldBack() throws {
        let lifts = Lifts()
        let bridge = bridge(lifts: lifts)
        #expect(try bridge.handle(press(at: Self.onClock)) == nil)
        #expect(lifts.made == 1)
    }

    @Test("A press passes through when it isn't on a Clock the restriction keeps closed", arguments: [
        ("not Full, or Thaw running", false, true, true, onClock),
        ("restriction not held", true, false, true, onClock),
        ("Clock hidden", true, true, false, onClock),
        ("beside the Clock", true, true, true, CGPoint(x: 100, y: 20)),
    ])
    func pressPassesThrough(_: String, allowed: Bool, held: Bool, visible: Bool, point: CGPoint) throws {
        let lifts = Lifts()
        let bridge = bridge(allowed: allowed, held: held, visible: visible, lifts: lifts)
        #expect(try bridge.handle(press(at: point)) != nil)
        #expect(lifts.made == 0)
    }

    @Test("The bridge's own replayed click passes through")
    func replayPassesThrough() throws {
        let replay = try #require(NotificationCenterEventReplay.clockClick(at: Self.onClock).first)
        #expect(bridge().handle(replay) != nil)
    }
}
