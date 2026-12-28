//
//  LayoutMicroInteractionTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
struct LayoutMicroInteractionTests {
    @Test("A drag snaps into a section that takes it and refuses one that won't, never within its own or on its first entry")
    func sectionCrossing() {
        let start = ContinuousClock.now
        var drag = LayoutDragTaps(startingIn: .visible)
        let entries: [(MenuBarSectionName, Bool)] = [(.visible, true), (.hidden, true), (.hidden, true), (.alwaysHidden, false), (.visible, true)]
        let taps = entries.enumerated().map { step, entry in
            drag.enter(entry.0, accepts: entry.1, at: start + .seconds(step))
        }
        #expect(taps == [nil, .snap, nil, .refuse, .snap])

        var fromOutside = LayoutDragTaps()
        #expect([.hidden, .alwaysHidden].map { fromOutside.enter($0, accepts: true, at: start) } == [nil, .snap])
    }

    @Test("A pointer trembling on a boundary taps once, and crossing again after it settles taps again")
    func trembleOnBoundary() {
        let start = ContinuousClock.now
        var drag = LayoutDragTaps(startingIn: .visible)
        let trembles = [MenuBarSectionName.hidden, .visible, .hidden, .visible].enumerated().map { step, section in
            drag.enter(section, accepts: true, at: start + .milliseconds(60 * step))
        }
        #expect(trembles == [.snap, nil, nil, nil])
        #expect(drag.enter(.hidden, accepts: true, at: start + .milliseconds(180) + TapRepeatGuard<Int>.settle) == .snap)
        #expect(drag.enter(.alwaysHidden, accepts: true, at: start + .seconds(1)) == .snap, "another boundary isn't the tremble")
    }

    @Test("A drop taps once however many views report it", arguments: [(true, ThawTap.land), (false, .refuse)])
    func dropTapsOnce(accepted: Bool, tap: ThawTap) {
        var drag = LayoutDragTaps(startingIn: .visible)
        #expect(drag.release(accepted: accepted) == tap)
        #expect(drag.release(accepted: accepted) == nil)
    }

    @Test("Drop haptics pass the drop's answer through, and each tap feels different")
    func dropAnswersPassThrough() {
        LayoutDragHaptics.begin(in: .visible)
        LayoutDragHaptics.enter(.hidden, accepts: true)
        #expect(!LayoutDragHaptics.dropping(false))
        #expect(LayoutDragHaptics.landing(true))
        #expect(!LayoutDragHaptics.landing(false))
        #expect(Set([ThawTap.snap, .land, .refuse].map(\.pattern)).count == 3)
    }

    @Test("A slider snaps onto its default only under the finger, and not again while a trembling pointer stays there")
    func sliderDetent() {
        #expect(SliderDetent.reached(0, from: -2, to: 0, tolerance: 0.0001))
        #expect(!SliderDetent.reached(0, from: 0, to: 0, tolerance: 0.0001))
        #expect(!SliderDetent.reached(0, from: 0, to: 2, tolerance: 0.0001))
        #expect(SliderDetent.reached(1, from: 0.9, to: 0.999_999, tolerance: 0.05))

        let start = ContinuousClock.now
        var detent = SliderDetent(0, tolerance: 0.0001)
        #expect(detent.move(from: -2, to: 0, pointerDown: false, at: start) == nil, "the keyboard or a profile moved it")
        #expect(detent.move(from: -2, to: 0, pointerDown: true, at: start) == .snap)
        #expect(detent.move(from: -2, to: 0, pointerDown: true, at: start + .milliseconds(100)) == nil)
        #expect(detent.move(from: 2, to: 0, pointerDown: true, at: start + .seconds(1)) == .snap)
    }

    @Test("The list scrolls only near its edges, faster the deeper the pointer is")
    func autoscrollStep() {
        let height: CGFloat = 400
        #expect(LayoutListAutoscroll.step(pointerY: 200, viewportHeight: height) == 0)
        #expect(LayoutListAutoscroll.step(pointerY: 30, viewportHeight: height) < 0)
        #expect(LayoutListAutoscroll.step(pointerY: 0, viewportHeight: height) < LayoutListAutoscroll.step(pointerY: 30, viewportHeight: height))
        #expect(LayoutListAutoscroll.step(pointerY: -50, viewportHeight: height) == -LayoutListAutoscroll.maxStep)
        #expect(LayoutListAutoscroll.step(pointerY: 390, viewportHeight: height) > 0)
        #expect(LayoutListAutoscroll.step(pointerY: 30, viewportHeight: 60) == 0)
    }

    @Test("Autoscroll stays inside the content")
    func autoscrollClamp() {
        #expect(LayoutListAutoscroll.offset(5, by: -18, contentHeight: 1000, viewportHeight: 400) == 0)
        #expect(LayoutListAutoscroll.offset(590, by: 18, contentHeight: 1000, viewportHeight: 400) == 600)
        #expect(LayoutListAutoscroll.offset(0, by: 18, contentHeight: 300, viewportHeight: 400) == 0)
    }

    @Test("Moved rows light once the bar reports them, or after a moment when it reported first")
    func movedRowsFlash() async {
        let motion = LayoutListMotion()
        motion.revealPending()
        #expect(motion.flashing.isEmpty, "a layout change with no landed move lights nothing")

        motion.noteMoved(["a", "b"])
        motion.revealPending()
        #expect(motion.flashing == ["a", "b"])
        #expect(motion.scrollTarget?.id == "a")

        let quiet = LayoutListMotion()
        quiet.noteMoved(["c"])
        // Polled, since a fixed wait can outlast the flash on a busy machine.
        await waitUntil { quiet.flashing == ["c"] }
        #expect(quiet.flashing == ["c"], "a move whose report came first still lights")
        quiet.revealPending()
        #expect(quiet.flashing == ["c"], "and a later layout change doesn't light it again")
    }

    @Test("The list follows section changes through one subscription, however often it is asked")
    func sectionChangesAreFollowedOnce() async {
        let changes = CurrentValueSubject<Void, Never>(())
        let motion = LayoutListMotion()
        var runs = 0
        motion.followSectionChanges(changes.eraseToAnyPublisher()) { runs += 1 }
        motion.followSectionChanges(changes.eraseToAnyPublisher()) { runs += 100 }
        await waitUntil { runs > 0 }
        #expect(runs == 1, "the value sent on subscribing arrives once")
        changes.send(())
        await waitUntil { runs > 1 }
        #expect(runs == 2)

        weak var held: LayoutListMotion?
        do {
            let closing = LayoutListMotion()
            closing.followSectionChanges(changes.eraseToAnyPublisher()) { closing.revealPending() }
            closing.stopFollowingSectionChanges()
            held = closing
        }
        await waitUntil { held == nil }
        #expect(held == nil, "a closed list is let go")
    }

    @Test("Moving the same row again scrolls to it again")
    func repeatedMoveScrolls() {
        let motion = LayoutListMotion()
        motion.noteMoved(["a"])
        motion.revealPending()
        let first = motion.scrollTarget
        motion.noteMoved(["a"])
        motion.revealPending()
        #expect(motion.scrollTarget?.id == "a")
        #expect(motion.scrollTarget != first)
    }

    @Test("A checkbox click is the sweep's while it covers other rows and just after it moved them")
    func sweepClick() throws {
        let motion = LayoutListMotion()
        #expect(!motion.isSweepClick())

        let rows = [
            LayoutCheckboxSweep.Row(id: "a", span: 0 ... 10, isShown: true, isLocked: false),
            LayoutCheckboxSweep.Row(id: "b", span: 10 ... 20, isShown: true, isLocked: false),
        ]
        var sweep = try #require(LayoutCheckboxSweep(startingAt: "a", rows: rows))
        motion.sweep = sweep
        #expect(!motion.isSweepClick(), "a drag still on its first row leaves the click to the checkbox")
        sweep.extend(to: 15, rows: rows)
        motion.sweep = sweep
        #expect(motion.isSweepClick())

        motion.sweep = nil
        motion.noteBatchSweepEnded()
        #expect(motion.isSweepClick())
    }

    @Test("A sweep whose end never arrives is dropped once the mouse button is up, so later checkbox clicks count")
    func abandonedSweep() async throws {
        let motion = LayoutListMotion()
        let rows = [
            LayoutCheckboxSweep.Row(id: "a", span: 0 ... 10, isShown: true, isLocked: false),
            LayoutCheckboxSweep.Row(id: "b", span: 10 ... 20, isShown: true, isLocked: false),
        ]
        var sweep = try #require(LayoutCheckboxSweep(startingAt: "a", rows: rows))
        sweep.extend(to: 15, rows: rows)
        motion.sweep = sweep
        // As a sweep's first step does. No button is down here, so this is the moment after the release.
        motion.startAutoscroll()
        #expect(motion.isSweepClick(), "the release's own click still belongs to the sweep")

        await waitUntil { motion.sweep == nil }
        #expect(!motion.isSweepClick())
    }

    @Test("A drag that begins right after an abandoned sweep starts its own")
    func dragAfterAbandonedSweep() async throws {
        let motion = LayoutListMotion()
        let rows = [
            LayoutCheckboxSweep.Row(id: "a", span: 0 ... 10, isShown: true, isLocked: false),
            LayoutCheckboxSweep.Row(id: "b", span: 10 ... 20, isShown: true, isLocked: false),
        ]
        #expect(motion.stepSweep(from: "a", to: 5, rows: rows, isMouseDown: true).didStart)
        #expect(!motion.stepSweep(from: "a", to: 6, rows: rows, isMouseDown: true).didStart, "the drag under way keeps its sweep")

        motion.startAutoscroll()
        await waitUntil { motion.sweepInProgress(isMouseDown: true) == nil }
        try #require(motion.sweep != nil, "a new press is told apart before the cleanup runs")

        let last = motion.stepSweep(from: "a", to: 15, rows: rows, isMouseDown: false)
        #expect(!last.didStart && last.didChange, "the released drag's last step extends its own sweep")
        #expect(motion.sweep?.covered == ["a", "b"])

        #expect(motion.stepSweep(from: "b", to: 15, rows: rows, isMouseDown: true).didStart, "a new press starts over")
        #expect(motion.sweep?.startID == "b")
        #expect(motion.sweep?.covered == ["b"])
        #expect(!motion.stepSweep(from: "b", to: 5, rows: rows, isMouseDown: true).didStart, "the new drag then keeps its sweep")
    }
}

@MainActor
struct SearchRearrangementTests {
    private func placement(_ title: String, _ section: String?) -> MenuBarSearchResult.Placement {
        let tag = MenuBarItemTag(namespace: .string("com.example.\(title)"), title: title, instanceIndex: 0)
        return MenuBarSearchResult.Placement(id: MenuBarSearchModel.ItemID(tag: tag, windowID: nil), section: section)
    }

    @Test("The same rows under other headings are a move; a new query or a changed set is not")
    func rearrangement() {
        let before = [placement("a", "Visible"), placement("b", "Visible"), placement("c", "Hidden")]
        let moved = [placement("a", "Visible"), placement("c", "Visible"), placement("b", "Hidden")]
        #expect(MenuBarSearchModel.isRearrangement(from: before, to: moved))
        #expect(!MenuBarSearchModel.isRearrangement(from: before, to: before))
        #expect(!MenuBarSearchModel.isRearrangement(from: before, to: Array(before.prefix(2))))
        #expect(!MenuBarSearchModel.isRearrangement(from: before, to: [placement("a", nil), placement("b", nil), placement("d", nil)]))
        #expect(!MenuBarSearchModel.isRearrangement(from: before, to: moved, sameQuery: false), "a keystroke that reranks isn't a move")
    }
}

/// Timing for the layout bar's AppKit motion.
@MainActor
@Suite("Layout bar motion")
struct LayoutBarMotionTests {
    @Test("A view placed without sliding moves at once, and a slide leaves the shared context's timing alone")
    func placeScopesItsTiming() {
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        LayoutBarMotion.place(view, sliding: false, at: CGPoint(x: 30, y: 2))
        #expect(view.frame.origin == CGPoint(x: 30, y: 2))

        let before = NSAnimationContext.current.duration
        LayoutBarMotion.place(view, sliding: true, at: CGPoint(x: 50, y: 2))
        #expect(NSAnimationContext.current.duration == before)
        var point = [Float](repeating: 0, count: 2)
        LayoutBarMotion.easeOut.getControlPoint(at: 1, values: &point)
        #expect(point == [0.23, 1])
    }

    @Test("A fade sets the model alpha and animates the layer from what is on screen")
    func fadeAnimatesTheLayer() throws {
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        LayoutBarMotion.fade(view, to: 0.6)
        #expect(view.alphaValue == 0.6)
        let fade = try #require(view.layer?.animation(forKey: "layoutBarFade") as? CABasicAnimation)
        #expect(fade.fromValue as? Float == 1)
        #expect(fade.toValue as? Float == 0.6)

        let still = NSView(frame: .zero)
        still.wantsLayer = true
        LayoutBarMotion.fade(still, to: 1)
        #expect(still.layer?.animation(forKey: "layoutBarFade") == nil, "nothing to fade")
    }

    @Test("The badge grows from its center with a fade, and Reduce Motion keeps only the fade")
    func badgeAppearance() throws {
        let group = try #require(LayoutBarMotion.badgeAppearance(size: CGSize(width: 20, height: 10), reduceMotion: false) as? CAAnimationGroup)
        let grow = try #require(group.animations?.first as? CASpringAnimation)
        let from = try #require((grow.fromValue as? NSValue)?.caTransform3DValue)
        let center = CGPoint(x: 10, y: 5)
        let moved = CGPoint(x: center.x * from.m11 + center.y * from.m21 + from.m41, y: center.x * from.m12 + center.y * from.m22 + from.m42)
        #expect(abs(moved.x - center.x) < 0.001 && abs(moved.y - center.y) < 0.001, "the center stays put")
        #expect(abs(from.m11 - 0.85) < 0.001)

        let reduced = LayoutBarMotion.badgeAppearance(size: CGSize(width: 20, height: 10), reduceMotion: true)
        #expect((reduced as? CABasicAnimation)?.keyPath == "opacity")
    }
}
