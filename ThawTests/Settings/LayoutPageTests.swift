//
//  LayoutPageTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreGraphics
import Foundation
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

@MainActor
@Suite("Layout shows one warning at a time, the most serious first", .scratchDefaults)
struct LayoutBannerTests {
    private func banner(
        denied: Bool = false,
        outOfReach: Bool = false,
        outOfRoom: Bool = false,
        hiddenByMacOS: Bool = false,
        recording: Bool = true,
        capturePaused: Bool = false
    ) -> LayoutBanner? {
        LayoutBanner.mostSerious(
            isDeniedBySystem: denied,
            hasItemsOutOfReach: outOfReach,
            isOutOfRoom: outOfRoom,
            hasItemsMacOSHides: hiddenByMacOS,
            hasScreenRecording: recording,
            isCapturePaused: capturePaused
        )
    }

    @Test("Thaw switched off in System Settings outranks everything")
    func deniedComesFirst() {
        #expect(banner(denied: true, outOfReach: true, recording: false) == .deniedBySystem)
    }

    @Test("Items out of reach outrank a missing Screen Recording grant")
    func outOfReachComesSecond() {
        #expect(banner(outOfReach: true, recording: false) == .outOfReach)
    }

    @Test("macOS hiding items for lack of room ranks after items out of reach and before Screen Recording")
    func outOfRoomComesThird() {
        #expect(banner(outOfReach: true, outOfRoom: true) == .outOfReach)
        #expect(banner(outOfRoom: true, recording: false) == .outOfRoom)
        #expect(!LayoutBanner.allowsTips(beside: .outOfRoom))
    }

    @Test("Items macOS leaves off a bar with room rank after a bar out of room and before Screen Recording")
    func hiddenByMacOSComesFourth() {
        #expect(banner(outOfRoom: true, hiddenByMacOS: true) == .outOfRoom)
        #expect(banner(hiddenByMacOS: true, recording: false) == .hiddenByMacOS)
        #expect(!LayoutBanner.allowsTips(beside: .hiddenByMacOS))
    }

    @Test("An app outside Applications can be moved unless it sits in a Library folder; elsewhere or unknown is ordinary")
    func placeOfAnApp() {
        #expect(HiddenByMacOSWarning.place(of: URL(fileURLWithPath: "/Users/someone/Downloads/Meter.app")) == .movable)
        #expect(HiddenByMacOSWarning.place(of: URL(fileURLWithPath: "/Users/someone/Library/Application Support/Drive/Drive.app")) == .keptByItsApp)
        #expect(HiddenByMacOSWarning.place(of: URL(fileURLWithPath: "/Applications/Drive.app")) == .ordinary)
        #expect(HiddenByMacOSWarning.place(of: URL(fileURLWithPath: "/System/Library/CoreServices/Siri.app")) == .ordinary)
        #expect(HiddenByMacOSWarning.place(of: nil) == .ordinary)
    }

    @Test("The warning blames the folder only when it holds for every item, and asks for a move only when every app can be moved")
    func hiddenByMacOSMessage() {
        let movable = HiddenByMacOSWarning.Item(name: "Meter", place: .movable)
        let kept = HiddenByMacOSWarning.Item(name: "Drive", place: .keptByItsApp)
        let ordinary = HiddenByMacOSWarning.Item(name: "Clock", place: .ordinary)
        func text(_ items: [HiddenByMacOSWarning.Item]) -> String { String(localized: HiddenByMacOSWarning.message(for: items)) }

        #expect(text([movable]).contains("Move the app into Applications"))
        #expect(text([kept]).contains("can’t be moved") && !text([kept]).contains("Move the app"))
        #expect(text([movable, kept]).contains("can’t be moved") && !text([movable, kept]).contains("Move the app"))
        #expect(!text([kept, ordinary]).contains("Applications folder"))
        let namesake = HiddenByMacOSWarning.Item(name: "Meter", place: .ordinary)
        #expect(text([movable, namesake]).contains("leaves Meter off") && !text([movable, namesake]).contains("Applications folder"))
        #expect([[movable], [kept], [movable, kept], [kept, ordinary]].allSatisfy { text($0).contains("Native hiding method") })
    }

    @Test("The items macOS is not drawing are named in bar order, each name once")
    func namesNotDrawn() {
        let items = [item("Alpha", windowID: 1), item("Beta", windowID: 2), item("Gamma", windowID: 3), item("Beta", windowID: 4)]
        let tags = Set([items[2].tag, items[1].tag, items[3].tag])
        #expect(LayoutBanner.namesNotDrawn(visibleItems: items, notDrawnTags: tags) == ["Beta", "Gamma"])
        #expect(LayoutBanner.namesNotDrawn(visibleItems: items, notDrawnTags: []).isEmpty)
    }

    @Test("Move to Hidden takes each Visible item macOS is not drawing, in bar order")
    func itemsNotDrawn() {
        let items = [item("Alpha", windowID: 1), item("Beta", windowID: 2), item("Gamma", windowID: 3)]
        let notDrawn = LayoutBanner.itemsNotDrawn(visibleItems: items, notDrawnTags: [items[2].tag, items[0].tag])
        #expect(notDrawn.map(\.tag) == [items[0].tag, items[2].tag])
        #expect(LayoutBanner.itemsNotDrawn(visibleItems: items, notDrawnTags: []).isEmpty)
    }

    private func item(_ title: String, windowID: CGWindowID) -> MenuBarItem {
        // No process has these PIDs, so the name comes from the namespace.
        ItemsFixture.item(
            title, tag: MenuBarItemTag(namespace: .string("com.example.\(title)"), title: title, instanceIndex: Int(windowID)),
            x: CGFloat(windowID) * 30, y: 3, windowID: windowID, ownerPID: 999_999, sourcePID: 999_999
        )
    }

    @Test("A missing Screen Recording grant shows when nothing worse is true")
    func screenRecordingComesLast() {
        #expect(banner(recording: false) == .noScreenRecording)
        #expect(banner() == nil)
    }

    @Test("A capture macOS left unanswered shows when nothing else is wrong")
    func capturePauseComesLast() {
        #expect(banner(capturePaused: true) == .capturePaused)
        #expect(banner(recording: false, capturePaused: true) == .noScreenRecording)
    }

    @Test("Tips show beside no warning or the Screen Recording one, and not beside a broken state")
    func tipsStayAwayFromBrokenStates() {
        #expect(LayoutBanner.allowsTips(beside: nil))
        #expect(LayoutBanner.allowsTips(beside: .noScreenRecording))
        #expect(!LayoutBanner.allowsTips(beside: .outOfReach))
        #expect(!LayoutBanner.allowsTips(beside: .deniedBySystem))
    }
}

/// The line about macOS keeping system items showed above every refusal, including an unresponsive app.
@MainActor
@Suite("Layout refusal notice", .serialized, .scratchDefaults)
struct LayoutRefusalNoticeTests {
    private func height(for refusal: LayoutBarFeedbackCenter.Refusal?, appState: AppState) -> CGFloat {
        appState.layoutFeedback.clear()
        if let refusal {
            appState.layoutFeedback.post(refusal)
        }
        let host = NSHostingView(rootView: LayoutRefusalNotice().environment(appState).frame(width: 480))
        host.layoutSubtreeIfNeeded()
        return host.fittingSize.height
    }

    @Test("The system-items line shows only for refusals about system items")
    func systemLineOnlyWhenItApplies() {
        let appState = AppState()
        let system = height(for: LayoutBarFeedbackCenter.itemCannotMove(itemName: "Clock", section: .hidden), appState: appState)
        let other = height(for: LayoutBarFeedbackCenter.ownerUnresponsive(itemName: "Stuck"), appState: appState)
        let none = height(for: nil, appState: appState)
        #expect(system > other)
        #expect(other > none)
        appState.layoutFeedback.clear()
    }
}

/// Keeps the Layout pane and Simple Mode off a spinner that never resolves. The overlay's
/// deadline is armed by the preload's timeout, so a path that skips the preload must arm it itself.
@MainActor
@Suite("Layout bars loading plan")
struct LayoutBarsLoadingPlanTests {
    @Test("Without items, a denied grant resolves at once and a granted one preloads; with items nothing loads", arguments: [
        (false, false, LayoutBarsLoading.PreloadPlan.resolveWithoutLoading, true),
        (false, true, .preload, false),
        (true, false, .nothingToLoad, false),
        (true, true, .nothingToLoad, false),
    ])
    func plan(hasItems: Bool, hasScreenRecording: Bool, expected: LayoutBarsLoading.PreloadPlan, armsDeadline: Bool) {
        let plan = LayoutBarsLoading.preloadPlan(hasItems: hasItems, hasScreenRecordingPermission: hasScreenRecording)
        #expect(plan == expected)
        #expect(plan.armsDeadlineImmediately == armsDeadline)
    }
}

@Suite("Group drop target")
struct GroupDropTargetTests {
    private let group = UUID()
    private let other = UUID()

    @Test("A row that gains the pointer becomes the target, whatever was before")
    func gainingThePointer() {
        #expect(GroupDropTarget.after(true, on: group, current: nil) == group)
        #expect(GroupDropTarget.after(true, on: group, current: other) == group)
    }

    @Test("A row that loses the pointer clears the target only if it was the target")
    func losingThePointer() {
        #expect(GroupDropTarget.after(false, on: group, current: group) == nil)
        // Another row took over in the meantime.
        #expect(GroupDropTarget.after(false, on: group, current: other) == other)
        #expect(GroupDropTarget.after(false, on: group, current: nil) == nil)
    }
}
