//
//  ClickSafetyTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import Testing
@testable import Thaw

@Suite(.scratchDefaults)
struct ClickSafetyTests {
    private static let screens = [
        CGRect(x: 0, y: 0, width: 2560, height: 1440),
        CGRect(x: 2560, y: 290, width: 1710, height: 1107),
    ]

    @Test("Synthetic clicks follow the pointer only in its display's top bar")
    func clickUsesTopBar() {
        let bounds = CGRect(x: 2400, y: 5, width: 24, height: 24)
        let lower = Self.screens[1]
        for y: CGFloat in [290, 307, 324] {
            #expect(ClickTargetCheck.clickPoint(
                for: bounds, pointer: CGPoint(x: 4100, y: y), display: lower,
                menuBarHeight: 34, displays: Self.screens
            ) == CGPoint(x: 4122, y: 307))
        }
        for point in [CGPoint(x: 4100, y: 325), CGPoint(x: 4100, y: 1390), CGPoint(x: 2000, y: 307)] {
            #expect(ClickTargetCheck.clickPoint(
                for: bounds, pointer: point, display: lower,
                menuBarHeight: 34, displays: Self.screens
            ) == CGPoint(x: 2412, y: 17))
        }
    }

    @Test("A click meant for another display's bar lands there, and aims by the pointer once that display is gone")
    func clickAimsAtChosenBar() {
        let bounds = CGRect(x: 2400, y: 5, width: 24, height: 24)
        #expect(ClickTargetCheck.clickPoint(for: bounds, onBarOf: Self.screens[1], displays: Self.screens) == CGPoint(x: 4122, y: 307))
        #expect(ClickTargetCheck.clickPoint(for: bounds, onBarOf: Self.screens[0], displays: Self.screens) == CGPoint(x: 2412, y: 17))
        let unplugged = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        #expect(ClickTargetCheck.clickPoint(for: bounds, onBarOf: unplugged, displays: Self.screens) == nil)
    }

    @Test("A lower bar is safe to click, while frames below it and host windows are refused")
    func lowerDisplayClickSafety() {
        let seated = CGRect(x: 3600, y: 295, width: 24, height: 24)
        let parked = CGRect(x: 3600, y: 1068, width: 24, height: 24)
        let host = CGRect(x: 2560, y: 295, width: 1000, height: 24)
        #expect(ClickTargetCheck.rejection(for: seated, barWidth: 1710, displays: Self.screens) == nil)
        #expect(ClickTargetCheck.rejection(for: parked, barWidth: 1710, displays: Self.screens) == .offBar)
        #expect(ClickTargetCheck.rejection(for: host, barWidth: 1710, displays: Self.screens) == .tooWide)
    }

    @Test
    func `a seated item frame is clicked`() {
        #expect(ClickTargetCheck.rejection(for: CGRect(x: 1400, y: 0, width: 24, height: 30), barWidth: 1512, displays: Self.screens) == nil)
    }

    @Test("A frame folded behind the native overflow arrow is refused")
    func foldedBehindOverflowIsRefused() {
        let overflow = [CGRect(x: 971, y: 1, width: 18, height: 30)]
        #expect(ClickTargetCheck.rejection(
            for: CGRect(x: 904, y: 4.5, width: 84, height: 24),
            barWidth: 1512,
            displays: Self.screens,
            overflowBounds: overflow
        ) == .foldedBehindOverflow)
        #expect(ClickTargetCheck.rejection(
            for: CGRect(x: 1101, y: 4.5, width: 68, height: 24),
            barWidth: 1512,
            displays: Self.screens,
            overflowBounds: overflow
        ) == nil)
        // Synthesized folded provenance is refused even when live overflow bounds are unavailable.
        #expect(ClickTargetCheck.rejection(
            for: CGRect(x: 904, y: 4.5, width: 84, height: 24),
            barWidth: 1512,
            displays: Self.screens,
            overflowBounds: [],
            synthesizedFolded: true
        ) == .foldedBehindOverflow)
    }

    @MainActor
    @Test("ClickAim.safeClickPoint refuses a frame whose destination display overflows over it")
    func safeClickPointChecksDestinationOverflow() {
        let frame = CGRect(x: 904, y: 4.5, width: 84, height: 24)
        let expectedDestination = ClickAim.targetFrame(for: frame)
        var observedDestination: CGRect?
        let blockedPoint = ClickAim.safeClickPoint(for: frame, overflowBoundsProvider: { dest in
            observedDestination = dest
            return [CGRect(x: dest.maxX - 17, y: dest.minY, width: 18, height: 30)]
        })
        #expect(observedDestination == expectedDestination)
        #expect(blockedPoint == nil)
        #expect(ClickAim.safeClickPoint(for: frame, overflowBoundsProvider: { _ in [] }) == expectedDestination.center)
    }

    @Test
    func `parked, off-bar, empty and too-wide frames are refused`() {
        #expect(ClickTargetCheck.rejection(for: CGRect(x: -1, y: 0, width: 24, height: 30), barWidth: 1512, displays: Self.screens) == .parked)
        #expect(ClickTargetCheck.rejection(for: CGRect(x: 7, y: 1068, width: 24, height: 30), barWidth: 1512, displays: Self.screens) == .offBar)
        #expect(ClickTargetCheck.rejection(for: .zero, barWidth: 1512, displays: Self.screens) == .empty)
        #expect(ClickTargetCheck.rejection(for: .null, barWidth: 1512, displays: Self.screens) == .empty)
        #expect(ClickTargetCheck.rejection(for: CGRect(x: 0, y: 0, width: 1512, height: 30), barWidth: 1512, displays: Self.screens) == .tooWide)
    }

    @Test
    func `a wide status item with text is clicked, and the width check needs a bar`() {
        let textItem = CGRect(x: 900, y: 0, width: 320, height: 30)
        #expect(ClickTargetCheck.rejection(for: textItem, barWidth: 1512, displays: Self.screens) == nil)
        #expect(ClickTargetCheck.rejection(for: CGRect(x: 0, y: 0, width: 3000, height: 30), barWidth: 0, displays: Self.screens) == nil)
    }

    @Test
    func `the width check uses the bar the frame sits on`() {
        let displays = [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: 1512, y: 0, width: 800, height: 600)]
        let textItem = CGRect(x: 900, y: 0, width: 450, height: 30)
        #expect(ClickTargetCheck.barWidth(for: textItem, displays: displays) == 1512)
        #expect(ClickTargetCheck.rejection(for: textItem, barWidth: ClickTargetCheck.barWidth(for: textItem, displays: displays), displays: displays) == nil)
        #expect(ClickTargetCheck.barWidth(for: CGRect(x: 1700, y: 0, width: 24, height: 30), displays: displays) == 800)
        #expect(ClickTargetCheck.barWidth(for: CGRect(x: -400, y: 0, width: 24, height: 30), displays: displays) == 1512)
        #expect(ClickTargetCheck.barWidth(for: textItem, displays: []) == 0)
    }

    @Test
    func `the budget allows a burst of clicks, then refuses until the window passes`() {
        var budget = SyntheticClickBudget()
        let start = ContinuousClock.now
        for offset in 0 ..< SyntheticClickBudget.limit {
            let taken = budget.take(now: start + .milliseconds(offset))
            #expect(taken)
        }
        let overBudget = budget.take(now: start + .seconds(1))
        #expect(!overBudget)
        let afterWindow = budget.take(now: start + SyntheticClickBudget.window + .milliseconds(1))
        #expect(afterWindow)
    }

    /// The click warps the pointer and waits before it can restore it, so that
    /// wait must not end early when the click is cancelled.
    @MainActor
    @Test("The event wait runs to its end when the click is cancelled")
    func eventSleepOutlastsCancellation() async {
        let manager = AppState().itemManager
        let wait = Duration.milliseconds(50)
        let task = Task { @MainActor in
            let start = ContinuousClock.now
            await manager.eventSleep(for: wait)
            return start.duration(to: .now)
        }
        task.cancel()
        let elapsed = await task.value
        #expect(elapsed >= wait)
    }
}
