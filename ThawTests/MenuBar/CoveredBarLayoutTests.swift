//
//  CoveredBarLayoutTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import Testing
@testable import Thaw
import ThawAXCore

/// The bar of 16:37, when the network readout in the Thaw Bar stood still.
@Suite("The still over the menu bar")
struct CoveredBarLayoutTests {
    private typealias Entry = MenuBarAgentWindow.Entry
    private static let apple: pid_t = 1, thaw: pid_t = 2, onePassword: pid_t = 3, aldente: pid_t = 4, istat: pid_t = 5
    private let bar = CGRect(x: 0, y: 0, width: 1728, height: 33)
    private let isMovable: (pid_t) -> Bool = { $0 != Self.apple }

    private func entry(_ pid: pid_t, _ x: CGFloat, _ width: CGFloat) -> Entry {
        Entry(ownerPID: pid, frame: CGRect(x: x, y: 0, width: width, height: 33))
    }

    private var before: [Entry] {
        [
            entry(Self.apple, 1137, 64.5), entry(Self.thaw, 1292, 21), entry(Self.onePassword, 1313, 20),
            entry(Self.apple, 1424, 22), entry(Self.aldente, 1454, 32), entry(Self.apple, 1486, 26), entry(Self.apple, 1562, 146),
        ]
    }

    private func layout(_ entries: [Entry]) -> CoveredBarLayout? {
        CoveredBarLayout(entries: entries, laneLeadingEdge: 965, bar: bar, isMovable: isMovable)
    }

    private func standing(_ layout: CoveredBarLayout, _ entries: [Entry], shown: Set<pid_t> = [], away: Set<pid_t> = []) -> CoveredBarLayout.Standing {
        layout.reading(of: entries, isMovable: isMovable, wasShown: shown.contains, wasAway: away.contains).standing
    }

    @Test("Everything that can move is covered, and the clock is not")
    func region() throws {
        let layout = try #require(layout(before))
        #expect(layout.region == CGRect(x: 965, y: 0, width: 521, height: 33))
        #expect(layout.seat(atX: 1320)?.ownerPID == Self.onePassword)
        #expect(layout.seat(atX: 1300)?.ownerPID == Self.thaw)
        #expect(layout.seat(atX: 1000) == nil)
    }

    @Test("The Thaw Bar inside the menu bar ends before the first item the still shows, wherever the items stand beneath it")
    func roomBesideTheStill() throws {
        let layout = try #require(layout(before + [entry(Self.thaw, 1000, 2)]))
        #expect(layout.itemFrames.map(\.minX).min() == 1137)
        let titles = [CGRect(x: 10, y: 0, width: 34, height: 33), CGRect(x: 44, y: 0, width: 300, height: 33)]
            .map { MenuBarTitleFrame(role: "AXMenuBarItem", frame: $0) }
        func end(_ taken: [CGRect]) -> CGFloat? {
            ThawBarMenuBarRoom.find(titles: titles, menuBar: bar, notch: nil, taken: taken)?.slot.upperBound
        }
        #expect(end(layout.itemFrames) == 1129)
        // Two made room, so the first one stands further right beneath the still.
        #expect(end([CGRect(x: 1190, y: 0, width: 64.5, height: 33)]) == 1182)
    }

    @Test("Nothing is covered with macOS's arrow up, or when nothing can move")
    func notCovered() {
        #expect(layout(before + [Entry(ownerPID: Self.apple, frame: CGRect(x: 1280, y: 0, width: 12, height: 33), isOverflowIndicator: true)]) == nil)
        #expect(layout([entry(Self.apple, 1562, 146)]) == nil)
    }

    @Test("The cover stays until every item is back where it was")
    func restored() throws {
        let layout = try #require(layout(before))
        let behind = [entry(Self.istat, 1233, 214), entry(Self.thaw, 1447, 21), entry(Self.apple, 1562, 146)]
        #expect(standing(layout, behind, shown: [Self.istat], away: [Self.onePassword, Self.aldente]) == .changing)
        #expect(standing(layout, before.filter { $0.ownerPID != Self.aldente }, away: [Self.aldente]) == .waiting)
        #expect(standing(layout, before + [Entry(ownerPID: Self.apple, frame: CGRect(x: 1280, y: 0, width: 12, height: 33), isOverflowIndicator: true)]) == .waiting)
        #expect(standing(layout, before) == .whole)
        // A timer pill that changed its width by itself holds nothing up.
        #expect(standing(layout, [entry(Self.apple, 1130, 71)] + before.dropFirst()) == .whole)
    }

    @Test("A smaller second display may have macOS's arrow up for good, and gets it back")
    func arrowOnSecondDisplay() throws {
        let arrow = Entry(ownerPID: Self.apple, frame: CGRect(x: 1280, y: 0, width: 12, height: 33), isOverflowIndicator: true)
        let layout = try #require(CoveredBarLayout(entries: before + [arrow], laneLeadingEdge: 965, bar: bar, allowsArrow: true, isMovable: isMovable))
        #expect(standing(layout, before + [arrow]) == .whole)
        #expect(standing(layout, before) == .waiting)
    }

    @Test("A readout that got wider, or an app that quit, does not hold the cover up")
    func restoredThoughChanged() throws {
        let layout = try #require(layout(before))
        let wider = [entry(Self.apple, 1131, 64.5), entry(Self.thaw, 1286, 21), entry(Self.onePassword, 1307, 26), entry(Self.apple, 1424, 22), entry(Self.aldente, 1454, 32)]
        #expect(standing(layout, wider) == .whole)
        let withoutOne = wider.filter { $0.ownerPID != Self.onePassword }
        #expect(standing(layout, withoutOne, away: [Self.onePassword]) == .waiting)
        #expect(layout.reading(of: withoutOne, isMovable: isMovable, isRunning: { $0 != Self.onePassword }).standing == .whole)
    }

    @Test("A timer and the Thaw icon stay live, found where the change beneath moved them")
    func liveSeats() throws {
        let layout = try #require(layout(before))
        let isLive: (pid_t) -> Bool = { $0 == Self.apple || $0 == Self.thaw }
        let behind = [entry(Self.apple, 1190, 64.5), entry(Self.istat, 1233, 200), entry(Self.thaw, 1440, 21), entry(Self.apple, 1464, 22), entry(Self.apple, 1486, 26), entry(Self.apple, 1562, 146)]
        let live = layout.liveSeats(among: behind, isLive: isLive).sorted { $0.seat.minX < $1.seat.minX }
        #expect(live.map(\.seat.minX) == [1137, 1292, 1424])
        #expect(live.map(\.now.minX) == [1190, 1440, 1464])
        // A pill that is gone: nothing of Apple's can be matched for certain, and the icon still can.
        #expect(layout.liveSeats(among: Array(behind.dropFirst()), isLive: isLive).map(\.seat.minX) == [1292])
    }

    @Test("The region is whole points, which is what a window can cover")
    func wholePoints() throws {
        let layout = try #require(CoveredBarLayout(entries: before, laneLeadingEdge: 980.5, bar: bar, isMovable: isMovable))
        #expect(layout.region == CGRect(x: 980, y: 0, width: 506, height: 33))
    }

    @Test("Apps with several items or a changing one are redrawn; a still icon is not")
    func targets() {
        func item(_ app: String, _ name: String, changes: Bool = false) -> CoveredBarTargets.Item {
            .init(identifier: "\(app):\(name)", app: app, changes: changes)
        }
        let items = [item("droppy", "0"), item("istat", "cpu"), item("tailscale", "0"), item("istat", "network"), item("meter", "0", changes: true)]
        #expect(CoveredBarTargets.apps(among: items) == ["istat", "meter"])
        #expect(CoveredBarTargets.apps(among: [item("droppy", "0")]).isEmpty)
    }
}
