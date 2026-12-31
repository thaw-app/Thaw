//
//  OverflowPillReservationsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawLayout

/// Field bar, macOS 27.3: a timer pill came and went, and the budget swung by its width with it.
@MainActor
@Suite("Room held for a pill that just left")
struct OverflowPillReservationsTests {
    private static let iStat = "com.bjango.istatmenus.status"
    private let clockAngel = CGRect(x: 988, y: 1, width: 64.5, height: 30)
    private let controls = ControlUIDs(visible: "thaw", hidden: "H", alwaysHidden: "AH")
    private let readouts = ["memory", "network", "cpu", "weather", "sensors"].map { "\(iStat):\(iStat).\($0)" }

    private var lane: [String] {
        readouts + ["thaw", "1password", "superwhisper", "kelvinshift", "dropbox", "wifi", "aldente"]
    }

    private var widths: [String: CGFloat] {
        let measured: [CGFloat] = [24, 24, 64, 46, 22, 23, 22, 31, 28, 26, 22, 30]
        return Dictionary(uniqueKeysWithValues: zip(lane, measured))
    }

    private func plan(_ budget: CGFloat) -> LayoutSolver.NotchOverflowResult {
        LayoutSolver.planNotchOverflow(
            desiredFiltered: lane + ["H", "AH"], unmanagedUIDs: [], controlUIDs: controls, sectionMap: [:],
            uidWidths: widths, availableWidth: budget, groups: MenuBarItemGroupPolicy.GroupSet(groups: [readouts])
        )
    }

    @Test("Pills are held by base identifier, both seats count, and the room lapses after the window")
    func pillIdentity() {
        #expect(OverflowPillReservations.baseIdentifier("com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel:1")
            == "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel")
        #expect(OverflowPillReservations.baseIdentifier("com.apple.MenuBarAgent:av-module-pill-7E57AEA0-BD99-4C0F-B332-2C6156E2978E")
            == "com.apple.MenuBarAgent:av-module-pill")
        #expect(OverflowPillReservations.baseIdentifier("com.example.app:Item-0") == "com.example.app:Item-0")
        let seat = CGRect(x: 1138.5, y: 1, width: 64.5, height: 30)
        #expect(OverflowPillReservations.coveredWidth([seat, seat]) == CGFloat(64.5))
        #expect(OverflowPillReservations.coveredWidth([seat, seat.offsetBy(dx: 80.5, dy: 0)]) == CGFloat(129))

        let start = ContinuousClock.now
        var pills = OverflowPillReservations()
        let base = "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel"
        _ = pills.shortfall(present: [(base, seat), (base + ":1", seat.offsetBy(dx: 80.5, dy: 0))], now: start)
        let narrowed = pills.shortfall(present: [(base, seat)], now: start.advanced(by: .seconds(2)))
        let lapsed = pills.shortfall(present: [], now: start.advanced(by: .seconds(11)))
        let after = pills.shortfall(present: [], now: start.advanced(by: .seconds(12)))
        #expect(narrowed == CGFloat(64.5))
        #expect(lapsed == 0)
        #expect(after == 0)
    }

    @Test("A pill leaving a quiet bar asks for one pass when its held room lapses, and that pass returns the unit")
    func heldPillRoomLapsesOnItsOwn() {
        let start = ContinuousClock.now
        var pills = OverflowPillReservations()
        let pill = (identifier: "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel", bounds: clockAngel)
        let present = pills.shortfall(present: [pill], now: start)
        #expect(present == 0)
        #expect(pills.releaseDelay(now: start) == nil, "a pill on the bar holds nothing back")

        let inside = start.advanced(by: .seconds(3))
        let held = pills.shortfall(present: [], now: inside)
        let delay = pills.releaseDelay(now: inside)
        #expect(held == CGFloat(64.5))
        #expect(delay == .seconds(7) + OverflowPillReservations.releaseMargin)
        let roomy = CGFloat(362 + 30)
        let concealed = plan(roomy - held).overflowUIDs
        #expect(!concealed.isEmpty, "inside the window the held room conceals")

        let after = inside.advanced(by: delay ?? .zero)
        let lapsed = pills.shortfall(present: [], now: after)
        #expect(lapsed == 0)
        #expect(pills.releaseDelay(now: after) == nil, "nothing is held, so no further pass is asked for")
        let returned = plan(roomy - lapsed)
        #expect(returned.overflowUIDs.isEmpty, "the pass the lapse asked for returns the unit")
    }

    // MARK: A pass

    private static let pill = ItemsFixture.item(
        "live-activity-pill-com.apple.ClockAngel", tag: MenuBarItemTag(namespace: .menuBarAgent, title: "live-activity-pill-com.apple.ClockAngel"),
        x: 420, width: 64, windowID: 9
    )

    private static func nativeManager() -> MenuBarItemManager {
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { true }
        return manager
    }

    @Test("While a fold waits for confirmation, a pill that just left does not let a concealed app back")
    func confirmingPassKeepsHeldRoom() throws {
        let display = CGMainDisplayID()
        let bounds = CGDisplayBounds(display)
        let arrow = CGRect(x: 100, y: 1, width: 18, height: 30)
        func capacity(_ overflowControls: [CGRect]) -> MenuBarCapacitySnapshot {
            MenuBarCapacitySnapshot(
                displayID: display, displayBounds: bounds, notchFrame: nil,
                applicationMenuFrame: CGRect(x: 0, y: 0, width: 100, height: 30), trailingBoundary: 500, overflowControlBounds: overflowControls
            )
        }
        let manager = Self.nativeManager()
        let start = ContinuousClock.now
        let before = manager.overflowReservations([Self.pill], on: display, isProfileItem: { _ in false }, now: start)
        let after = manager.overflowReservations([], on: display, isProfileItem: { _ in false }, now: start.advanced(by: .seconds(2)))
        let reference = try #require(after.measuredRoom(in: capacity([])))
        let available = try #require(after.room(in: capacity([arrow])))
        #expect(reference == 400)
        #expect(after.room(in: capacity([])) == before.room(in: capacity([])))
        #expect(available == before.room(in: capacity([arrow])))

        // 336 points with the pill's room held, 400 without it.
        let thaw = ItemsFixture.item("Thaw.ControlItem.Visible", bundle: "com.stonerl.Thaw", x: 200, width: 30, windowID: 1)
        let concealed = ItemsFixture.item("held-c", x: 130, width: 60, windowID: 2)
        let folded = ItemsFixture.item("held-p", x: -1, width: 40, windowID: 3)
        let seated = ItemsFixture.item("held-s", x: 230, width: 230, windowID: 4)
        let lane = [concealed, folded, seated]
        let controller = RecordingSectionController()
        for item in [thaw] + lane {
            controller.authoredSections[item.uniqueIdentifier] = .visible
        }
        controller.overflowHiddenIdentifiers = [concealed.uniqueIdentifier]
        controller.effectivelyConcealedIdentifiers = [concealed.uniqueIdentifier]
        let widths = Dictionary(uniqueKeysWithValues: ([thaw] + lane).map { ($0.uniqueIdentifier, $0.bounds.width) })
        var read = BarReadRecord()
        read.note(.init(hasFreshKnownInventory: true))
        let result = manager.planMacOS27Overflow(
            context: .init(
                display: .init(id: display, width: bounds.width), capacity: capacity([arrow]), referenceBudget: reference,
                availableWidth: available, geometricAvailableWidth: available, overflowControlBounds: [arrow],
                isNativeOverflowActive: true, usesCacheInventory: true, items: [thaw] + lane, visibleLive: lane, visibleControlWidth: 30,
                desiredFiltered: ([thaw] + lane).map(\.uniqueIdentifier) + ["H"], unmanagedUIDs: [],
                controlUIDs: ControlUIDs(visible: thaw.uniqueIdentifier, hidden: "H", alwaysHidden: nil),
                sectionMap: widths.mapValues { _ in MenuBarSection.Name.visible.rawValue }, uidWidths: widths,
                trailingLaneItemWidth: 360, collapsedWidthCount: 0, pillShortfall: after.pillShortfall
            ),
            controller: controller, screens: [bounds], lastRead: read
        )
        #expect(manager.overflowDeficits.hasPendingConfirmation)
        #expect(result.overflowUIDs == [concealed.uniqueIdentifier])
    }

    /// Three of three runs on a full 27.3 bar: 94.5 points were learned instead of 140.5, with 46 held for the microphone.
    @Test("A shortfall measured while a pill's room is held does not come out smaller by that room")
    func shortfallIsMeasuredAgainstTheWholeRoom() throws {
        let display = CGMainDisplayID()
        let bounds = CGDisplayBounds(display)
        let arrow = CGRect(x: 100, y: 1, width: 18, height: 30)
        func capacity(_ overflowControls: [CGRect]) -> MenuBarCapacitySnapshot {
            MenuBarCapacitySnapshot(
                displayID: display, displayBounds: bounds, notchFrame: nil,
                applicationMenuFrame: CGRect(x: 0, y: 0, width: 100, height: 30), trailingBoundary: 500, overflowControlBounds: overflowControls
            )
        }
        let manager = Self.nativeManager()
        let start = ContinuousClock.now
        _ = manager.overflowReservations([Self.pill], on: display, isProfileItem: { _ in false }, now: start)
        let held = manager.overflowReservations([], on: display, isProfileItem: { _ in false }, now: start.advanced(by: .seconds(2)))
        #expect(held.pillShortfall == 64)

        // macOS fits 260 of 400 points.
        let thaw = ItemsFixture.item("Thaw.ControlItem.Visible", bundle: "com.stonerl.Thaw", x: 120, width: 30, windowID: 1)
        let folded = ItemsFixture.item("held-p", x: -1, width: 30, windowID: 2)
        let seated = ItemsFixture.item("held-s", x: 150, width: 230, windowID: 3)
        let lane = [folded, seated]
        let controller = RecordingSectionController()
        for item in [thaw] + lane {
            controller.authoredSections[item.uniqueIdentifier] = .visible
        }
        let widths = Dictionary(uniqueKeysWithValues: ([thaw] + lane).map { ($0.uniqueIdentifier, $0.bounds.width) })
        let reference = try #require(held.measuredRoom(in: capacity([])))
        let available = try #require(held.room(in: capacity([arrow])))
        var read = BarReadRecord()
        for _ in 0 ..< NotShownOnBar.notShownStreakThreshold {
            read.note(.init(hasFreshKnownInventory: true))
            _ = manager.planMacOS27Overflow(
                context: .init(
                    display: .init(id: display, width: bounds.width), capacity: capacity([arrow]), referenceBudget: reference,
                    availableWidth: available, geometricAvailableWidth: available, overflowControlBounds: [arrow],
                    isNativeOverflowActive: true, usesCacheInventory: true, items: [thaw] + lane, visibleLive: lane, visibleControlWidth: 30,
                    desiredFiltered: ([thaw] + lane).map(\.uniqueIdentifier) + ["H"], unmanagedUIDs: [],
                    controlUIDs: ControlUIDs(visible: thaw.uniqueIdentifier, hidden: "H", alwaysHidden: nil),
                    sectionMap: widths.mapValues { _ in MenuBarSection.Name.visible.rawValue }, uidWidths: widths,
                    trailingLaneItemWidth: 290, collapsedWidthCount: 0, pillShortfall: held.pillShortfall
                ),
                controller: controller, screens: [bounds], lastRead: read
            )
        }
        #expect(manager.overflowDeficits.parkedLanes[display]?.width == CGFloat(140))
    }

    /// A 400 point lane where macOS fits 260: Thaw, one seated app and one concealed 30 point app.
    @MainActor
    private struct LearnedLane {
        let manager = OverflowPillReservationsTests.nativeManager()
        let controller = RecordingSectionController()
        let display = CGMainDisplayID()
        let thaw = ItemsFixture.item("Thaw.ControlItem.Visible", bundle: "com.stonerl.Thaw", x: 120, width: 30, windowID: 1)
        let concealed = ItemsFixture.item("held-c", x: -1, width: 30, windowID: 2)
        let seated = ItemsFixture.item("held-s", x: 150, width: 230, windowID: 3)
        let start = ContinuousClock.now

        init(room: CGFloat, heldRoom: CGFloat) {
            for item in [thaw, concealed, seated] {
                controller.authoredSections[item.uniqueIdentifier] = .visible
            }
            controller.overflowHiddenIdentifiers = [concealed.uniqueIdentifier]
            controller.effectivelyConcealedIdentifiers = [concealed.uniqueIdentifier]
            let uids = [concealed, seated].map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) }
            _ = manager.overflowDeficits.updateParkedLane(
                parkedItems: [.init(canonicalUID: uids[0], measuredWidth: 30)], isNativeOverflowActive: true, referenceBudget: room, seatedWidth: 260,
                competingUIDs: Set(uids), display: .init(id: display, width: CGDisplayBounds(display).width), heldRoom: heldRoom
            )
        }

        func overflow(pills: [MenuBarItem], after seconds: Int, isFreshRead: Bool = true) throws -> [String] {
            let bounds = CGDisplayBounds(display)
            let capacity = MenuBarCapacitySnapshot(
                displayID: display, displayBounds: bounds, notchFrame: nil,
                applicationMenuFrame: CGRect(x: 0, y: 0, width: 100, height: 30), trailingBoundary: 500, overflowControlBounds: []
            )
            let now = start.advanced(by: .seconds(seconds))
            let reservations = manager.overflowReservations(pills, on: display, isProfileItem: { _ in false }, now: now)
            let available = try #require(reservations.room(in: capacity))
            let lane = [concealed, seated]
            let widths = Dictionary(uniqueKeysWithValues: ([thaw] + lane).map { ($0.uniqueIdentifier, $0.bounds.width) })
            var read = BarReadRecord()
            if isFreshRead { read.note(.init(hasFreshKnownInventory: true)) }
            return try manager.planMacOS27Overflow(
                context: .init(
                    display: .init(id: display, width: bounds.width), capacity: capacity, referenceBudget: #require(reservations.measuredRoom(in: capacity)),
                    availableWidth: available, geometricAvailableWidth: available, overflowControlBounds: [],
                    isNativeOverflowActive: false, usesCacheInventory: true, items: [thaw] + lane, visibleLive: lane, visibleControlWidth: 30,
                    desiredFiltered: ([thaw] + lane).map(\.uniqueIdentifier) + ["H"], unmanagedUIDs: [],
                    controlUIDs: ControlUIDs(visible: thaw.uniqueIdentifier, hidden: "H", alwaysHidden: nil),
                    sectionMap: widths.mapValues { _ in MenuBarSection.Name.visible.rawValue }, uidWidths: widths,
                    trailingLaneItemWidth: 260, collapsedWidthCount: 0, pillShortfall: reservations.pillShortfall
                ),
                controller: controller, screens: [bounds], lastRead: read
            ).overflowUIDs
        }
    }

    @Test("A shortfall learned with a pill on the bar does not let an app into the room the pill leaves")
    func learnedShortfallKeepsHeldRoom() throws {
        let lane = LearnedLane(room: 336, heldRoom: 0)
        #expect(try lane.overflow(pills: [Self.pill], after: 0) == [lane.concealed.uniqueIdentifier])
        #expect(try lane.overflow(pills: [], after: 2) == [lane.concealed.uniqueIdentifier])
        #expect(try lane.overflow(pills: [], after: 11).isEmpty, "the room is free once the hold ends")
    }

    @Test("A shortfall learned while a pill's room is held does not take that room out twice")
    func shortfallLearnedDuringHoldCountsRoomOnce() throws {
        let lane = LearnedLane(room: 400, heldRoom: 64)
        _ = lane.manager.overflowReservations([Self.pill], on: lane.display, isProfileItem: { _ in false }, now: lane.start)
        #expect(try lane.overflow(pills: [], after: 2, isFreshRead: false) == [lane.concealed.uniqueIdentifier])
    }

    @Test("Room held under Native hiding is forgotten once it goes off")
    func nativeHidingOffForgetsHeldRoom() {
        let manager = Self.nativeManager()
        let start = ContinuousClock.now
        func shortfall(_ items: [MenuBarItem], after seconds: Int) -> CGFloat {
            manager.overflowReservations(items, on: CGMainDisplayID(), isProfileItem: { _ in false }, now: start.advanced(by: .seconds(seconds))).pillShortfall
        }
        #expect(shortfall([Self.pill], after: 0) == 0)
        #expect(shortfall([], after: 1) == 64)
        manager.host.isNativeHidingActive = { false }
        #expect(shortfall([], after: 2) == 0)
        manager.host.isNativeHidingActive = { true }
        #expect(shortfall([], after: 3) == 0)
    }
}
