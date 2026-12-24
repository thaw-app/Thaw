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

    @Test("Remove passes on only the checked apps, after checks were changed by hand, and Cancel removes nothing")
    func pressesPassOnTheChecks() async throws {
        let entries = ["com.example.gone", "com.example.old"].map { StaleMenuBarEntries.Entry(kind: .bundle, name: $0) }
        var removed = [Set<StaleMenuBarEntries.Entry>]()
        var cancels = 0
        let sheet = StaleEntriesSheet(entries: entries, unsure: [entries[1]], isRemoving: false, onCancel: { cancels += 1 }, onRemove: { removed.append($0) })
        let render = OffscreenRender(sheet.frame(width: 520, height: 420), size: CGSize(width: 520, height: 420))
        func boxes() -> [NSObject] { render.elements().filter { OffscreenAccessibility.role(of: $0) == .checkBox } }
        func values() -> [Int?] { boxes().map { ($0.value(forKey: "accessibilityValue") as? NSNumber)?.intValue } }
        await render.settle { values() == [1, 0] }
        try #require(values() == [1, 0])

        try render.press(String(localized: "Cancel"))
        #expect(cancels == 1)
        #expect(removed.isEmpty)

        OffscreenAccessibility.press(boxes()[0])
        await render.settle { values() == [0, 0] }
        OffscreenAccessibility.press(boxes()[1])
        #expect(await render.settle { values() == [0, 1] })
        try render.press("Remove 1 App from the List")
        #expect(removed == [[entries[1]]])
    }

    @Test("While apps are being removed the buttons are off, and a failure is shown on the sheet")
    func removingAndFailed() async throws {
        let entries = [StaleMenuBarEntries.Entry(kind: .bundle, name: "com.example.gone")]
        let sheet = StaleEntriesSheet(entries: entries, isRemoving: true, errorMessage: "No room left.", onCancel: {}, onRemove: { _ in })
        let render = OffscreenRender(sheet.frame(width: 520, height: 420), size: CGSize(width: 520, height: 420))
        await render.settle { render.shows("No room left.") }
        #expect(render.shows("No room left."))
        for label in [String(localized: "Cancel"), "Remove 1 App from the List"] {
            let button = try #require(render.elements(role: .button, label: label).first)
            #expect(!OffscreenAccessibility.isEnabled(button))
        }
    }
}
