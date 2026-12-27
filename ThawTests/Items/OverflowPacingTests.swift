//
//  OverflowPacingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@Suite("Overflow passes nobody asks for")
struct OverflowPacingTests {
    @Test("An unchanged pass with the arrow up asks for one follow-up, not a loop")
    func oneFollowUpPerArrow() {
        var pacing = OverflowPassPacing()
        let step1 = pacing.needsFollowUp(nativeOverflowActive: true, changed: false)
        #expect(step1)
        let step2 = pacing.needsFollowUp(nativeOverflowActive: true, changed: false)
        #expect(!step2)
        let step3 = pacing.needsFollowUp(nativeOverflowActive: true, changed: false)
        #expect(!step3)
    }

    @Test("The arrow going away or a changed pass allows the next follow-up")
    func followUpRearms() {
        var pacing = OverflowPassPacing()
        let step4 = pacing.needsFollowUp(nativeOverflowActive: true, changed: false)
        #expect(step4)
        let step5 = pacing.needsFollowUp(nativeOverflowActive: false, changed: false)
        #expect(!step5)
        let step6 = pacing.needsFollowUp(nativeOverflowActive: true, changed: false)
        #expect(step6)
        // A pass that concealed with the arrow up is checked again after a fresh read.
        let step7 = pacing.needsFollowUp(nativeOverflowActive: true, changed: true)
        #expect(step7)
        let step8 = pacing.needsFollowUp(nativeOverflowActive: true, changed: false)
        #expect(step8)
    }

    @Test("Without the arrow no follow-up is asked for")
    func noArrowNoFollowUp() {
        var pacing = OverflowPassPacing()
        let step9 = pacing.needsFollowUp(nativeOverflowActive: false, changed: false)
        #expect(!step9)
        let step10 = pacing.needsFollowUp(nativeOverflowActive: false, changed: true)
        #expect(!step10)
    }

    @Test("A rate-limited pass is delayed once, not dropped and not stacked")
    func oneDeferralAtATime() {
        var pacing = OverflowPassPacing()
        let step11 = pacing.beginDeferral()
        #expect(step11)
        let step12 = pacing.beginDeferral()
        #expect(!step12)
        pacing.endDeferral()
        let step13 = pacing.beginDeferral()
        #expect(step13)
    }

    /// Field fixture, macOS 27.3: the arrow left at 08:06:50.7 by Accessibility, and the engine still
    /// reported it up through 08:06:57, so each pass concealed more until 08:07:06.
    @Test("Every pass that conceals with the arrow up is verified, and a gone arrow stops it")
    func concealingPassesAreVerified() {
        var pacing = OverflowPassPacing()
        let first = pacing.needsFollowUp(nativeOverflowActive: true, changed: true)
        let second = pacing.needsFollowUp(nativeOverflowActive: true, changed: true)
        let gone = pacing.needsFollowUp(nativeOverflowActive: false, changed: true)
        #expect(first)
        #expect(second)
        #expect(!gone)
    }

    @Test("A pass nobody asked for waits for a Command-drag and its quiet period, under Native hiding only")
    func waitsForArranging() {
        func wait(native: Bool = true, observing: Bool = true, dragging: Bool = false, since: Duration? = nil) -> Duration? {
            MenuBarItemManager.arrangingWait(nativeHiding: native, observing: observing, isDragging: dragging, sinceDragEnd: since, quiet: .seconds(5))
        }
        #expect(wait(dragging: true) == .seconds(5))
        #expect(wait(since: .seconds(2)) == .seconds(3))
        #expect(wait(since: .seconds(5)) == nil)
        #expect(wait() == nil)
        #expect(wait(native: false, dragging: true) == nil)
        #expect(wait(observing: false, dragging: true) == nil)
    }

    @Test("While overflow conceals items the bar is read every eight seconds, and not otherwise")
    func roomReadsArePaced() {
        let start = ContinuousClock.now
        var reads = OverflowRoomReads()
        let idle = reads.isDue(isConcealing: false, at: start)
        let first = reads.isDue(isConcealing: true, at: start)
        let early = reads.isDue(isConcealing: true, at: start + .seconds(3))
        let next = reads.isDue(isConcealing: true, at: start + .seconds(9))
        #expect(!idle)
        #expect(first)
        #expect(!early)
        #expect(next)
    }

    /// Field log, macOS 27.3: one bar window throughout, so nothing else noticed the pill leave.
    @Test("A Live Activity missing from two reads in a row has left; one that flickers or arrives has not")
    func pillLeaves() {
        func pill(_ title: String) -> MenuBarItem {
            ItemsFixture.item(title, tag: MenuBarItemTag(namespace: .menuBarAgent, title: title), x: 900, windowID: 7)
        }
        let start = ContinuousClock.now
        let activity = OverflowRoomReads.pills(in: [pill("live-activity-pill-com.example.food:1"), pill("Clock")])
        #expect(activity == ["com.apple.MenuBarAgent:live-activity-pill-com.example.food"])

        var reads = OverflowRoomReads()
        _ = reads.isDue(isConcealing: true, at: start)
        let missedOnce = reads.hasPillLeft(cached: activity, onBar: [])
        let looksAgain = reads.isDue(isConcealing: true, at: start + .seconds(3))
        let back = reads.hasPillLeft(cached: activity, onBar: activity)
        let missedAfter = reads.hasPillLeft(cached: activity, onBar: [])
        let partial = reads.hasPillLeft(cached: activity, onBar: nil)
        let missedPastPartial = reads.hasPillLeft(cached: activity, onBar: [])
        let missedTwice = reads.hasPillLeft(cached: activity, onBar: [])
        let arrived = reads.hasPillLeft(cached: [], onBar: activity)
        #expect(!missedOnce)
        #expect(looksAgain)
        #expect(!back)
        #expect(!missedAfter)
        #expect(!partial)
        #expect(!missedPastPartial, "a read that missed part of the bar starts the count over")
        #expect(missedTwice)
        #expect(!arrived)
    }

    @Test("A miss from before a pause in the reads doesn't count toward the two in a row")
    func missGoesStale() {
        let start = ContinuousClock.now
        var reads = OverflowRoomReads()
        _ = reads.isDue(isConcealing: true, at: start)
        _ = reads.hasPillLeft(cached: ["pill"], onBar: [])
        let resumes = reads.isDue(isConcealing: true, at: start + .seconds(30))
        let afterPause = reads.hasPillLeft(cached: ["pill"], onBar: [])
        #expect(resumes)
        #expect(!afterPause)
    }

    @MainActor
    @Test("Once two reads miss a Live Activity the bar is published again, and never while overflow hides nothing", .scratchDefaults, arguments: [true, false])
    func freedRoomPublishes(hidesItems: Bool) async {
        let manager = MenuBarItemManager()
        let settings = AppSettings()
        settings.layout.enableMenuBarItemOverflow = true
        manager.configuration = settings
        let controller = RecordingSectionController(order: [:])
        controller.overflowHiddenIdentifiers = hidesItems ? ["com.example.Away:Away"] : []
        manager.host.isNativeHidingActive = { true }
        manager.host.sectionController = { controller }
        let icon = ItemsFixture.item("Thaw", tag: .visibleControlItem, x: 1000, windowID: 1)
        let activity = ItemsFixture.item("live", tag: MenuBarItemTag(namespace: .menuBarAgent, title: "live-activity-pill-com.example.food:1"), x: 900, windowID: 7)
        manager.itemCache[.visible] = [activity, icon]
        var published = 0
        var reads = OverflowRoomReads()
        for expected in [0, 1] {
            await manager.readBarForFreedRoom(&reads, read: { [icon] }, publish: { _ in published += 1 })
            #expect(published == (hidesItems ? expected : 0))
        }

        var paused = OverflowRoomReads()
        await manager.readBarForFreedRoom(&paused, read: { [icon] }, publish: { _ in published += 1 })
        manager.host.isUserDraggingItem = { true }
        await manager.readBarForFreedRoom(&paused, read: { [icon] }, publish: { _ in published += 1 })
        manager.host.isUserDraggingItem = { false }
        let missed = paused.hasPillLeft(cached: OverflowRoomReads.pills(in: [activity]), onBar: [])
        #expect(!missed, "the miss from before the drag is forgotten")
    }
}
