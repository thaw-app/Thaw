//
//  StatusItemControllerTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
@testable import PunktoApp
import Testing

struct StatusItemControllerTests {
    @Test(arguments: [
        (showsBar: true, canToggle: true, isShowingHidden: false, expected: StatusItemController.BarRequest.toggleBar),
        (showsBar: false, canToggle: true, isShowingHidden: false, expected: .toggleApps),
        (showsBar: true, canToggle: false, isShowingHidden: false, expected: .toggleApps),
        (showsBar: true, canToggle: true, isShowingHidden: true, expected: .toggleApps),
    ])
    func `a bar request opens the bar only with it on and the apps hidden, and otherwise shows or hides them`(
        state: (showsBar: Bool, canToggle: Bool, isShowingHidden: Bool, expected: StatusItemController.BarRequest)
    ) {
        let request = StatusItemController.barRequest(showsBar: state.showsBar, canToggle: state.canToggle, isShowingHidden: state.isShowingHidden)
        #expect(request == state.expected)
    }

    private let screen = NSRect(x: 0, y: 0, width: 1512, height: 982)
    private let corner = NSRect(x: 1160, y: 949, width: 0, height: 0)

    @Test
    func `the panel opens under the item while the item is on a screen`() {
        let item = NSRect(x: 1300, y: 949, width: 24, height: 33)
        #expect(StatusItemController.anchorFrame(itemFrame: item, screens: [screen], corner: corner) == item)
    }

    @Test(arguments: [
        nil,
        NSRect(x: 1300, y: 949, width: 0, height: 0),
        NSRect(x: -5000, y: 949, width: 24, height: 33),
    ])
    func `without an item on a screen the panel opens at the corner`(item: NSRect?) {
        #expect(StatusItemController.anchorFrame(itemFrame: item, screens: [screen], corner: corner) == corner)
    }
}
