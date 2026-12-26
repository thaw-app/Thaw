//
//  PunktoClockBridgeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import notify
@testable import PunktoEngine
import Testing

/// Only presses are sent in: a release would replay a real click.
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

    private func bridge(
        allowed: Bool = true,
        held: Bool = true,
        visible: Bool = true,
        liftable: Bool = true,
        lifts: Lifts = Lifts()
    ) throws -> PunktoClockBridge {
        PunktoClockBridge(
            restriction: .init(
                isHeld: { held },
                isVisible: { _ in visible },
                lift: {
                    lifts.made += 1
                    return liftable
                },
                restore: {}
            ),
            items: { [Self.clock] },
            isAllowed: { allowed },
            bands: { [CGRect(x: 0, y: 0, width: 1470, height: 40)] },
            panelPresenting: { false },
            defaults: try #require(UserDefaults(suiteName: "PunktoClockBridgeTests.\(UUID())"))
        )
    }

    @Test("A permission change is counted and synchronizes the bridge, then twice more", .timeLimit(.minutes(1)))
    func accessChangeSynchronizes() async throws {
        let notice = "com.stonerl.Thaw.tests.\(UUID().uuidString)"
        let (reads, continuation) = AsyncStream.makeStream(of: UInt64.self)
        let bridge = PunktoClockBridge(
            restriction: .init(isHeld: { false }, isVisible: { _ in false }, lift: { false }, restore: {}),
            items: { [] },
            isAllowed: {
                continuation.yield(EventTapTrust.accessChangeCount)
                return false
            },
            bands: { [] },
            accessNotice: notice
        )
        var counts = reads.makeAsyncIterator()
        bridge.synchronize()
        let before = try #require(await counts.next())

        notify_post(notice)
        for change in 1 ... 3 {
            #expect(await counts.next() == before + UInt64(change))
        }
        withExtendedLifetime(bridge) {}
    }

    private func press(at point: CGPoint) throws -> CGEvent {
        let event = try #require(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left))
        // A new event carries the modifier keys held down right now.
        event.flags = []
        return event
    }

    @Test("A press on the Clock while Full holds the restriction is held back and lifts it")
    func clockPressIsHeldBack() throws {
        let lifts = Lifts()
        let bridge = try bridge(lifts: lifts)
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
        let bridge = try bridge(allowed: allowed, held: held, visible: visible, lifts: lifts)
        #expect(try bridge.handle(press(at: point)) != nil)
        #expect(lifts.made == 0)
    }

    @Test("An Option-press on the Clock passes through")
    func modifiedPressPassesThrough() throws {
        let lifts = Lifts()
        let bridge = try bridge(lifts: lifts)
        let event = try press(at: Self.onClock)
        event.flags = .maskAlternate
        #expect(bridge.handle(event) != nil)
        #expect(lifts.made == 0)
    }

    @Test("A press on the Clock passes through when the restriction can't be lifted")
    func unliftablePressPassesThrough() throws {
        let lifts = Lifts()
        let bridge = try bridge(liftable: false, lifts: lifts)
        #expect(try bridge.handle(press(at: Self.onClock)) != nil)
        #expect(lifts.made == 1)
    }

    @Test("The bridge's own replayed click passes through")
    func replayPassesThrough() throws {
        let replay = try #require(MenuBarEventReplay.clockClick(at: Self.onClock).first)
        #expect(try bridge().handle(replay) != nil)
    }
}
