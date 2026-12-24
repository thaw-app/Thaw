//
//  StaleEntriesSheetTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import Testing
@testable import Thaw

/// Reads the accessibility tree as VoiceOver does.
@MainActor
@Suite("Accessibility of the removed apps sheet", .serialized, .scratchDefaults)
struct StaleEntriesSheetTests {
    @Test("The removed apps sheet has a heading, a checkbox per app that says its state, off where unsure, and named buttons")
    func removedAppsSheet() async throws {
        let entries = ["com.example.gone", "com.example.old"].map { StaleMenuBarEntries.Entry(kind: .bundle, name: $0) }
        let sheet = StaleEntriesSheet(entries: entries, unsure: [entries[1]], isRemoving: false, onCancel: {}, onRemove: { _ in })
        let render = OffscreenRender(sheet.frame(width: 520, height: 420), size: CGSize(width: 520, height: 420))
        let cancel = String(localized: "Cancel")
        await render.settle(within: .seconds(20)) { !render.elements(role: .button, label: cancel).isEmpty }
        #expect(render.elements(role: .button, label: cancel).count == 1)
        let title = String(localized: "Apps no longer on this Mac")
        #expect(render.elements().contains { element in
            OffscreenAccessibility.role(of: element) == NSAccessibility.Role(rawValue: "AXHeading") && [
                OffscreenAccessibility.label(of: element), OffscreenAccessibility.string("accessibilityValue", of: element),
            ].contains(title)
        })
        let boxes = render.elements().filter { OffscreenAccessibility.role(of: $0) == .checkBox }
        #expect(boxes.compactMap(OffscreenAccessibility.label(of:)).filter { !$0.isEmpty } == entries.map(\.name))
        #expect(boxes.map { ($0.value(forKey: "accessibilityValue") as? NSNumber)?.intValue } == [1, 0])
    }
}
