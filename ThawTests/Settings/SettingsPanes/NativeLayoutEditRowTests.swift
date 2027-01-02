//
//  NativeLayoutEditRowTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

/// Reads the accessibility tree as VoiceOver does.
@MainActor
@Suite("Accessibility of Layout's Edit row", .serialized, .scratchDefaults)
struct NativeLayoutEditRowTests {
    @Test("The line gives the next step, and the way back only once an edit has hidden something", arguments: [
        (true, true, nil, "Drag an item to Hidden, then choose Done."),
        (true, false, "Back.", "Arrange freely; nothing is hidden until you finish."),
        (false, false, "Back.", "Items in Hidden stay off the menu bar. Back."),
        (false, false, nil, "Choose Edit to move items between sections."),
        (false, true, "Back.", "Choose Edit to move items between sections."),
    ] as [(Bool, Bool, String?, String)])
    func hint(isEditing: Bool, isNothingHidden: Bool, wayBack: String?, expected: String) {
        #expect(NativeLayoutEditStatus.hint(isEditing: isEditing, isNothingHidden: isNothingHidden, finish: "Done", wayBack: wayBack) == expected)
    }

    @Test("The line names the button that ends the edit", arguments: [(true, "Done"), (false, "Stop Editing")])
    func finishButton(ownsDefaultAction: Bool, title: String) async {
        let appState = LayoutEditorWorld().appState
        let edit = NativeLayoutEdit()
        edit.begin(hold: OverflowArrangingHold())
        let row = NativeLayoutEditRow(edit: edit, itemManager: appState.itemManager, ownsDefaultAction: ownsDefaultAction).environment(appState)
        let render = OffscreenRender(row, size: CGSize(width: 900, height: 40))
        #expect(await render.settle { render.shows("Drag an item to Hidden, then choose \(title).") })
        #expect(render.elements(role: .button, label: title).count == 1)
    }

    @Test("The Edit button is named for what it does next, beside a line that says the state")
    func editRow() async {
        let appState = LayoutEditorWorld().appState
        let item = MenuBarItem.fixture("Only", x: 200)
        var cache = MenuBarItemCache(displayID: nil)
        cache[.visible] = [item]
        appState.itemManager.itemCache = cache
        let edit = NativeLayoutEdit()
        let row = NativeLayoutEditRow(edit: edit, itemManager: appState.itemManager).environment(appState)
        let render = OffscreenRender(row, size: CGSize(width: 900, height: 40))
        let locked = "Choose Edit to move items between sections."
        await render.settle { render.shows(locked) }
        #expect(render.shows(locked))
        #expect(render.elements(role: .button, label: String(localized: "Edit")).count == 1)

        let hold = OverflowArrangingHold()
        edit.begin(hold: hold)
        let editing = "Drag an item to Hidden, then choose Done."
        await render.settle { render.shows(editing) }
        #expect(render.shows(editing))
        #expect(render.elements(role: .button, label: String(localized: "Done")).count == 1)

        // The bar's order is the same before and after, so only the section says it is hidden.
        cache[.visible] = []
        cache[.hidden] = [item]
        appState.itemManager.itemCache = cache
        edit.end()
        let wayBack = SimpleModeHowItWorks.show(settings: appState.settings)
        #expect(await render.settle { render.texts().contains { $0.hasSuffix(wayBack) } }, "after Done it says how to see them again")
    }
}
