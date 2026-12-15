//
//  ThawIconGestureRowsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw

/// General's Thaw icon section drawn off screen, against an app state that is never started.
@MainActor
@Suite("The Thaw icon's gestures in General", .serialized, .scratchDefaults)
struct ThawIconGestureRowsTests {
    private static let size = CGSize(width: 760, height: 1600)
    private static let tileLabel = "\(Constants.displayName) icon to try gestures on"

    private func page(simpleMode: Bool = false, alwaysHidden: Bool) -> OffscreenRender<AnyView> {
        let appState = AppState()
        appState.settings.layout.enableAlwaysHiddenSection = alwaysHidden
        let pane = GeneralSettingsPane(settings: appState.settings.general)
            .environment(\.settingsSimpleMode, simpleMode)
        return OffscreenRender(settingsPage: pane, appState: appState, size: Self.size)
    }

    private func tile(in page: OffscreenRender<AnyView>) -> NSObject? {
        page.elements().first { OffscreenAccessibility.label(of: $0) == Self.tileLabel }
    }

    @Test("With Always Hidden on, Full Mode lists every gesture, and Simple Mode leaves out the double-click choice", arguments: [false, true])
    func rowsByMode(simpleMode: Bool) async {
        let page = page(simpleMode: simpleMode, alwaysHidden: true)
        let texts = await page.texts(once: "Shows or hides Always Hidden items")
        for label in ["Click", "Option-click", "Shows or hides Always Hidden items", "Right-click"] {
            #expect(texts.contains(label), "\(label) in \(texts)")
        }
        #expect(texts.contains("Double-click") == !simpleMode)
        #expect(!texts.contains { $0.contains("for settings") }, "a right click opens the pane, not settings")
    }

    @Test("Without Always Hidden, Option-click has no row and the double-click row offers to open Layout")
    func withoutAlwaysHidden() async {
        let page = page(alwaysHidden: false)
        let texts = await page.texts(once: "Always Hidden is off")
        #expect(!texts.contains("Option-click"))
        #expect(!page.elements(role: .button, label: "Open Layout").isEmpty)
    }

    @Test("The tile has an action for each gesture, and trying one names what it does")
    func tryingAGesture() async throws {
        let page = page(alwaysHidden: true)
        await page.settle { tile(in: page) != nil }
        let actions = try #require(tile(in: page).flatMap {
            OffscreenAccessibility.object("accessibilityCustomActions", of: $0) as? [NSAccessibilityCustomAction]
        })
        #expect(actions.map(\.name) == ["Click", "Double-click", "Option-click", "Right-click"])

        let doubleClick = try #require(actions.first { $0.name == "Double-click" })
        if let handler = doubleClick.handler {
            _ = handler()
        } else if let target = doubleClick.target as? NSObject, let selector = doubleClick.selector {
            _ = target.perform(selector, with: doubleClick)
        }
        func values() -> [String] {
            guard let tile = tile(in: page) else { return [] }
            return ["accessibilityValue", "accessibilityValueDescription"].compactMap { OffscreenAccessibility.string($0, of: tile) }
        }
        await page.settle { values().contains("Shows Always Hidden items") }
        #expect(values().contains("Shows Always Hidden items"), "\(values())")
    }
}
