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
@Suite("Recorded order when menu bar items come and go")
struct ArrivalOrderRestoreTests {
    private func preserved(
        saved: [String],
        mirrored: [String],
        previous: Set<String>,
        current: Set<String>
    ) -> [String]? {
        OrderRecording.visibleOrderPreservedAcrossInventoryChange(
            savedOrder: saved,
            mirroredOrder: mirrored,
            previousLive: previous,
            currentLive: current
        )
    }

    @Test("An arrival that shuffles the items already there keeps their recorded sequence")
    func arrivalShuffleKeepsRecordedSequence() {
        let result = preserved(
            saved: ["a", "b", "c"],
            mirrored: ["new", "c", "a", "b"],
            previous: ["a", "b", "c"],
            current: ["a", "b", "c", "new"]
        )
        #expect(result == ["new", "a", "b", "c"])
    }

    @Test("The newcomer stays in the slot macOS gave it")
    func newcomerKeepsItsSlot() {
        let result = preserved(
            saved: ["a", "b", "c"],
            mirrored: ["b", "new", "a", "c"],
            previous: ["a", "b", "c"],
            current: ["a", "b", "c", "new"]
        )
        #expect(result == ["a", "new", "b", "c"])
    }

    @Test("An arrival that leaves the others in order changes nothing")
    func orderlyArrivalIsLeftAlone() {
        let result = preserved(
            saved: ["a", "b", "c"],
            mirrored: ["a", "new", "b", "c"],
            previous: ["a", "b", "c"],
            current: ["a", "b", "c", "new"]
        )
        #expect(result == nil)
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

    @Test("A departure or replacement cannot save a new order for the items that stayed")
    func departureAndSwapKeepRecordedOrder() {
        #expect(preserved(
            saved: ["a", "b", "c"],
            mirrored: ["c", "b", "a"],
            previous: ["a", "b", "c"],
            current: ["a", "c"]
        ) == ["a", "b", "c"])
        #expect(preserved(
            saved: ["a", "b", "c"],
            mirrored: ["c", "a", "new"],
            previous: ["a", "b", "c"],
            current: ["a", "c", "new"]
        ) == ["a", "c", "new"])
    }

    @Test("An item leaving on its own does not trigger a write")
    func orderlyDepartureIsLeftAlone() {
        #expect(preserved(
            saved: ["a", "b", "c"],
            mirrored: ["a", "b", "c"],
            previous: ["a", "b", "c"],
            current: ["a", "c"]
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
