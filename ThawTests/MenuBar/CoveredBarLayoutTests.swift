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
    private static let apple: pid_t = 1, thaw: pid_t = 2, onePassword: pid_t = 3, aldente: pid_t = 4, istat: pid_t = 5, droppy: pid_t = 6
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

    @Test("A clicked item may open once the others are back, though macOS still lists the app that left")
    func settledAroundClicked() throws {
        let layout = try #require(layout(before))
        let clicked = entry(Self.droppy, 1260, 32)
        let leaving = entry(Self.istat, 1330, 214)
        func isSettled(_ entries: [Entry]) -> Bool {
            layout.isSettled(around: [Self.droppy], among: entries, isMovable: isMovable)
        }
        #expect(isSettled(before + [clicked]))
        #expect(isSettled(before + [clicked, leaving]))
        // It fitted beside the others and still holds that room, so the clicked item will slide into it.
        #expect(!isSettled([entry(Self.apple, 969, 71)] + before.dropFirst() + [entry(Self.droppy, 1040, 32), entry(Self.istat, 1072, 214)]))
        #expect(layout.reading(of: before + [leaving], isMovable: isMovable, wasShown: { $0 == leaving.ownerPID }).standing == .changing)
        // Not drawn yet, one still missing, the arrow up, or the others still pushed aside by the app that leaves.
        #expect(!isSettled(before))
        #expect(!isSettled(before.filter { $0.ownerPID != Self.aldente } + [clicked]))
        #expect(!isSettled(before + [clicked, Entry(ownerPID: Self.apple, frame: CGRect(x: 1240, y: 0, width: 12, height: 33), isOverflowIndicator: true)]))
        #expect(!isSettled([entry(Self.droppy, 1046, 32), entry(Self.thaw, 1078, 21), entry(Self.onePassword, 1099, 20), leaving, entry(Self.aldente, 1454, 32)]))
        // Drawn right of where the icon was, since one that belongs right of the icon is not back.
        #expect(!isSettled([entry(Self.droppy, 1401, 32), entry(Self.thaw, 1433, 21), entry(Self.aldente, 1454, 32)]))
    }

    @Test("An app launched meanwhile holds no menu up, as it stays where it is")
    func settledBesideLaunched() throws {
        let layout = try #require(layout(before))
        let bar = [entry(Self.apple, 969, 71)] + before.dropFirst() + [entry(Self.droppy, 1040, 32), entry(Self.istat, 1072, 214)]
        #expect(layout.isSettled(around: [Self.droppy], among: bar, isMovable: isMovable, isLeaving: { _ in false }))
        #expect(!layout.isSettled(around: [Self.droppy], among: bar, isMovable: isMovable, isLeaving: { $0 == Self.istat }))
    }

    @Test("A clicked item may open once nothing that makes room is over it or still pushes it aside")
    func undisturbed() throws {
        let layout = try #require(layout(before))
        func isUndisturbed(_ entries: [Entry]) -> Bool {
            layout.isUndisturbed([Self.droppy], among: entries, isLeaving: { $0 == Self.istat })
        }
        let clicked = entry(Self.droppy, 1000, 32)
        #expect(isUndisturbed(before + [clicked]))
        #expect(!isUndisturbed(before), "not drawn yet")
        #expect(!isUndisturbed(before + [clicked, entry(Self.istat, 1010, 60)]), "drawn over it")
        #expect(!isUndisturbed(before + [clicked, entry(Self.istat, 1050, 60)]), "holds room right of it")
        #expect(isUndisturbed(before + [clicked, entry(Self.istat, 1310, 20)]), "listed beneath one that stays")
        #expect(isUndisturbed(before + [clicked, entry(Self.istat, 970, 25)]), "left of it")
    }

    @Test("A readout that got wider, or a folder icon left of the clicked item, does not hold its menu up")
    func settledThoughMoved() throws {
        let layout = try #require(layout(before + [entry(Self.thaw, 1271, 21)]))
        let folderMoved = before + [entry(Self.thaw, 1239, 21), entry(Self.droppy, 1260, 32)]
        #expect(layout.isSettled(around: [Self.droppy], among: folderMoved, isMovable: isMovable))
        let plain = try #require(self.layout(before))
        let wider = [entry(Self.droppy, 1254, 32), entry(Self.thaw, 1286, 21), entry(Self.onePassword, 1307, 26), entry(Self.aldente, 1454, 32)]
        #expect(plain.isSettled(around: [Self.droppy], among: wider, isMovable: isMovable))
        #expect(!plain.isSettled(around: [Self.droppy], among: wider + [entry(Self.istat, 1100, 154)], isMovable: isMovable))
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

/// A press on the still opens the item once it is back where the still shows it.
@Suite("An item pressed on the still is back at its place")
struct CoveredBarSeatReturnTests {
    /// Two timers in the field: the second was drawn at 1266.5 while covered and returns to 1212.
    private let seat = CoveredBarLayout.Seat(ownerPID: 7, frame: CGRect(x: 1212, y: 0, width: 64.5, height: 33))

    @Test("Off its place it is not back, however still it stands")
    func displacedTimer() {
        #expect(!seat.isBack(at: CGRect(x: 1266.5, y: 0, width: 64.5, height: 33)))
    }

    @Test("At its place it is back, also when it changed its width there")
    func returned() {
        #expect(seat.isBack(at: seat.frame))
        #expect(seat.isBack(at: seat.frame.offsetBy(dx: 0.5, dy: 0)))
        #expect(seat.isBack(at: CGRect(x: 1218, y: 0, width: 58.5, height: 33)))
    }
}
