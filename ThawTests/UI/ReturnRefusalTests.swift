//
//  ReturnRefusalTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

@MainActor
@Suite("Return refusal", .serialized, .scratchDefaults)
struct ReturnRefusalTests {
    @Test("In Search, Return with no result is refused until the query changes")
    func searchRefusesUntilTheQueryChanges() throws {
        let world = LayoutEditorWorld()
        world.seat([LayoutEditorWorld.item("Clock")])
        let panel = MenuBarSearchPanel()
        panel.performSetup(with: world.appState, displayInvalidations: PassthroughSubject<Void, Never>())
        let refusal = panel.model.returnRefusal
        let returnKey = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
            context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: UInt16(KeyCode.returnKey.rawValue)
        ))
        panel.model.searchText = "zzzz"

        #expect(panel.handleKeyDown(returnKey) == nil)
        #expect(refusal.isShown)
        #expect(refusal.count == 1)
        #expect(panel.handleKeyDown(returnKey) == nil)
        #expect(refusal.count == 2, "each refusal shakes again")

        panel.model.searchText = "zzz"
        #expect(!refusal.isShown)
        #expect(refusal.count == 2)
    }

    @Test("The content a refusal shake wraps still lays out while it shakes")
    func shakenContentStillLaysOut() async {
        let refusal = ReturnRefusal()
        let view = NSHostingView(rootView: Text(verbatim: "zzzz").modifier(RefusalShake(refusal: refusal)))
        view.frame = NSRect(x: 0, y: 0, width: 200, height: 40)
        view.layoutSubtreeIfNeeded()
        refusal.refuse()
        for _ in 0 ..< 20 {
            view.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .milliseconds(20))
        }
        #expect(view.fittingSize.width > 0)
    }
}
