//
//  ArrivalOrderRestoreTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Recorded order across an arrival")
struct ArrivalOrderRestoreTests {
    private func preserved(
        saved: [String],
        mirrored: [String],
        previous: Set<String>,
        current: Set<String>
    ) -> [String]? {
        OrderRecording.visibleOrderPreservedAcrossArrival(
            savedOrder: saved,
            mirroredOrder: mirrored,
            previousLive: previous,
            currentLive: current
        )
    }

    struct Arrival: CustomTestStringConvertible, Sendable {
        let testDescription: String
        let mirrored: [String]
        let expected: [String]?
    }

    @Test("An arrival beside a, b and c keeps their recorded sequence", arguments: [
        Arrival(testDescription: "An arrival that shuffles the others", mirrored: ["new", "c", "a", "b"], expected: ["new", "a", "b", "c"]),
        Arrival(testDescription: "The newcomer stays in the slot macOS gave it", mirrored: ["b", "new", "a", "c"], expected: ["a", "new", "b", "c"]),
        Arrival(testDescription: "An arrival that leaves the others in order", mirrored: ["a", "new", "b", "c"], expected: nil),
    ])
    func arrivalKeepsRecordedSequence(_ arrival: Arrival) {
        let result = preserved(
            saved: ["a", "b", "c"],
            mirrored: arrival.mirrored,
            previous: ["a", "b", "c"],
            current: ["a", "b", "c", "new"]
        )
        #expect(result == arrival.expected)
    }

    @Test("A reorder with the same items is the user's drag and is mirrored")
    func dragWithoutArrivalIsMirrored() {
        let result = preserved(
            saved: ["a", "b", "c"],
            mirrored: ["c", "a", "b"],
            previous: ["a", "b", "c"],
            current: ["a", "b", "c"]
        )
        #expect(result == nil)
    }

    @Test("A departure, or a swap of one item for another, is not an arrival")
    func departureAndSwapAreNotArrivals() {
        #expect(preserved(
            saved: ["a", "b", "c"],
            mirrored: ["c", "a"],
            previous: ["a", "b", "c"],
            current: ["a", "c"]
        ) == nil)
        #expect(preserved(
            saved: ["a", "b", "c"],
            mirrored: ["c", "a", "new"],
            previous: ["a", "b", "c"],
            current: ["a", "c", "new"]
        ) == nil)
    }

    @Test("An item that comes back takes its recorded slot, not the one macOS gave it")
    func returningItemTakesItsRecordedSlot() {
        // Focus left the bar and came back on the far left; the others did not move.
        let result = preserved(
            saved: ["notion", "raycast", "focus", "sound"],
            mirrored: ["focus", "notion", "raycast", "sound"],
            previous: ["notion", "raycast", "sound"],
            current: ["notion", "raycast", "sound", "focus"]
        )
        #expect(result == ["notion", "raycast", "focus", "sound"])
    }

    @Test("Returning items are restored while a new item keeps its slot")
    func returningAndNewItemsTogether() {
        // Issue 1410: Focus and Sound came back beside Now Playing, which is new.
        let result = preserved(
            saved: ["notion", "tailscale", "raycast", "focus", "sound", "wifi"],
            mirrored: ["nowplaying", "focus", "sound", "notion", "tailscale", "raycast", "wifi"],
            previous: ["notion", "tailscale", "raycast", "wifi"],
            current: ["nowplaying", "focus", "sound", "notion", "tailscale", "raycast", "wifi"]
        )
        #expect(result == ["nowplaying", "notion", "tailscale", "raycast", "focus", "sound", "wifi"])
    }

    @Test("A returning item already in its recorded slot changes nothing")
    func returningItemInPlaceIsLeftAlone() {
        let result = preserved(
            saved: ["a", "b", "c"],
            mirrored: ["a", "b", "c"],
            previous: ["a", "c"],
            current: ["a", "b", "c"]
        )
        #expect(result == nil)
    }

    @Test("Saved entries for closed apps keep their slots")
    func closedAppEntriesAreUntouched() {
        let result = preserved(
            saved: ["a", "closed", "b"],
            mirrored: ["new", "b", "closed", "a"],
            previous: ["a", "b"],
            current: ["a", "b", "new"]
        )
        #expect(result == ["new", "a", "closed", "b"])
    }

    @Test("The arrival restore enforces order without drags or user privileges")
    func arrivalRestoreReasonIsWriteOnly() {
        let reason = LayoutChangeReason.arrivalRestore
        #expect(reason.permitsOrderEnforcement)
        #expect(reason.isPositionWriteOnly)
        #expect(!reason.isUserInitiated)
        #expect(!reason.isAuthoredEdit)
        #expect(!LayoutChangeReason.userReorder.isPositionWriteOnly)
    }
}
