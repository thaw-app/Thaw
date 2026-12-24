//
//  NativeLayoutEditRowTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import Testing
@testable import Thaw

/// Reads the accessibility tree as VoiceOver does.
@MainActor
@Suite("Accessibility of Layout's Edit row", .serialized, .scratchDefaults)
struct NativeLayoutEditRowTests {
    @Test("The Edit button is named for what it does next, beside a line that says the state")
    func editRow() async {
        let world = LayoutEditorWorld()
        let edit = NativeLayoutEdit()
        let render = OffscreenRender(NativeLayoutEditRow(edit: edit, itemManager: world.appState.itemManager), size: CGSize(width: 700, height: 40))
        let locked = String(localized: "Edit to arrange the menu bar.")
        await render.settle(within: .seconds(20)) { render.shows(locked) }
        #expect(render.shows(locked))
        #expect(render.elements(role: .button, label: String(localized: "Edit")).count == 1)

        let hold = OverflowArrangingHold()
        edit.begin(hold: hold)
        let editing = String(localized: "Arrange freely; nothing is hidden until you finish.")
        await render.settle(within: .seconds(20)) { render.shows(editing) }
        #expect(render.shows(editing))
        #expect(render.elements(role: .button, label: String(localized: "Done")).count == 1)
        edit.end()
    }
}
