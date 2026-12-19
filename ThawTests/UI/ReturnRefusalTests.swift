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
        let (panel, returnKey) = try searchPanel(in: world)
        let refusal = panel.model.returnRefusal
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

    @Test("Closing Search takes its refusal away, also when Remember last search keeps the query")
    func closingSearchClearsTheRefusal() throws {
        let world = LayoutEditorWorld()
        let (panel, returnKey) = try searchPanel(in: world)
        Defaults.set(true, forKey: .rememberSearchQuery)
        panel.model.searchText = "zzzz"
        #expect(panel.handleKeyDown(returnKey) == nil)
        #expect(panel.model.returnRefusal.isShown)

        panel.close()
        #expect(panel.model.searchText == "zzzz")
        #expect(!panel.model.returnRefusal.isShown)
    }

    @Test("In the sidebar's search, Return with no match is refused until the query changes; under the icon it isn't")
    func sidebarRefusesUntilTheQueryChanges() throws {
        let pane = IconPaneFixture.pane(IconPaneFixture.content())
        let refusal = pane.state.returnRefusal
        let returnKey = try IconPaneFixture.key(36, "\r")
        try IconPaneFixture.type("zzz", into: pane)
        #expect(pane.handle(returnKey) === returnKey, "under the icon Return doesn't search")
        #expect(!refusal.isShown)

        pane.state.frame = IconPaneFixture.sidebar
        #expect(pane.handle(returnKey) == nil)
        #expect(refusal.isShown)
        #expect(pane.handle(returnKey) == nil)
        #expect(refusal.count == 2, "each refusal shakes again")

        #expect(try pane.handle(IconPaneFixture.key(51)) == nil)
        #expect(!refusal.isShown)
        #expect(refusal.count == 2)
    }

    @Test("With the keyboard on one of Search's buttons, Return passes on and nothing is refused")
    func returnOnAButtonIsNotRefused() throws {
        let world = LayoutEditorWorld()
        let (panel, returnKey) = try searchPanel(in: world)
        let button = Focusable()
        panel.contentView?.addSubview(button)
        try #require(panel.makeFirstResponder(button))
        panel.model.searchText = "zzzz"

        #expect(panel.handleKeyDown(returnKey) === returnKey)
        #expect(!panel.model.returnRefusal.isShown)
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

    @Test("A refusal swings the content both ways and brings it back to rest within 0.4 s")
    func shakeSwingsAndSettles() throws {
        let timeline = KeyframeTimeline(initialValue: CGFloat.zero) { RefusalShake.swing }
        let offsets = stride(from: 0, through: timeline.duration, by: 0.01).map { timeline.value(time: $0) }

        #expect(try #require(offsets.min()) < -4)
        #expect(try #require(offsets.max()) > 4)
        #expect(timeline.duration < 0.4)
        #expect(timeline.value(time: timeline.duration) == 0)
    }

    /// The panel holds the world's app state weakly, so the caller keeps world.
    private func searchPanel(in world: LayoutEditorWorld) throws -> (MenuBarSearchPanel, NSEvent) {
        world.seat([LayoutEditorWorld.item("Clock")])
        let panel = MenuBarSearchPanel()
        panel.performSetup(with: world.appState, displayInvalidations: PassthroughSubject<Void, Never>())
        let returnKey = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
            context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: UInt16(KeyCode.returnKey.rawValue)
        ))
        return (panel, returnKey)
    }
}

/// Takes the keyboard as a focused button does under Full Keyboard Access.
private final class Focusable: NSView {
    override var acceptsFirstResponder: Bool { true }
}
