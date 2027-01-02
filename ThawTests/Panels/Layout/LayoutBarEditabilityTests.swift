//
//  LayoutBarEditabilityTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("A Layout bar that takes no edits refuses its AppKit input", .serialized, .scratchDefaults)
struct LayoutBarEditabilityTests {
    @Test("Presses on a locked bar go nowhere; presses elsewhere and keys pass", arguments: [
        NSEvent.EventType.leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown,
    ])
    func lockedBarSwallowsPresses(type: NSEvent.EventType) throws {
        let press = try TestEvents.mouse(type)
        #expect(LayoutSelectionInteraction.passingLocked(press, hitsBar: true) == nil)
        #expect(LayoutSelectionInteraction.passingLocked(press, hitsBar: false) === press)
        let key = try TestEvents.key(0, "a")
        #expect(LayoutSelectionInteraction.passingLocked(key, hitsBar: true) === key)
    }

    @Test("The bar's items and drop target follow the scroll view's editability")
    func containerFollowsScrollView() {
        let appState = AppState()
        let bar = LayoutBarScrollView(appState: appState, section: .visible, selection: LayoutSelectionModel())
        let container = bar.documentView?.subviews.compactMap { $0 as? LayoutBarContainer }.first
        #expect(container?.isEditable == true)
        bar.isEditable = false
        #expect(container?.isEditable == false)
        bar.isEditable = true
        #expect(container?.isEditable == true)
    }
}
