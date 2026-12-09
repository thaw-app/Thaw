//
//  ControlItemAccessibilityNameTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Darwin
import MenuBarModel
import Testing
@testable import Thaw
@testable import ThawAXProvider

/// The names VoiceOver reads for Thaw's own items, and checks that the menu bar walk still recognizes them.
@Suite("Control item VoiceOver names")
struct ControlItemAccessibilityNameTests {
    @Test("The icon is named after the app and each divider after its section")
    func names() {
        #expect(ControlItemIdentifier.visible.accessibilityName == Constants.displayName)
        #expect(ControlItemIdentifier.hidden.accessibilityName == "Hidden section")
        #expect(ControlItemIdentifier.alwaysHidden.accessibilityName == "Always Hidden section")
    }

    /// The walk reads the label as the item's description; a divider's drag sliver also gives it the title "|".
    private func walkedLabels(_ identifier: ControlItemIdentifier, dividerTitle: String?) -> AXItemLabels {
        AXItemLabels(
            identifier: identifier.rawValue,
            childIdentifier: nil,
            accessibilityDescription: identifier.accessibilityName,
            childDescription: nil,
            axTitle: identifier == .visible ? nil : dividerTitle
        )
    }

    @Test("Named control items read from the menu bar are still recognized as Thaw's own", arguments: [nil, "|"])
    func walkRecognizesNamedItems(dividerTitle: String?) throws {
        let raw = ControlItemIdentifier.allCases.enumerated().compactMap { index, identifier in
            MenuBarItemAXProvider.rawItem(
                namespace: .thaw,
                labels: walkedLabels(identifier, dividerTitle: dividerTitle),
                fallbackIndex: 0,
                bounds: CGRect(x: 100 + 30 * index, y: 0, width: 22, height: 24),
                ownerPID: getpid()
            ).item
        }
        var items = MenuBarItemAXProvider.assemble(raw)
        #expect(items.map(\.tag) == ControlItemIdentifier.allCases.map(\.tag))
        #expect(items.first?.tag.matchesVisibleControlItem == true)

        let dividers = try #require(ControlItemPair(items: &items))
        #expect(dividers.hidden.tag == .hiddenControlItem)
        #expect(dividers.alwaysHidden?.tag == .alwaysHiddenControlItem)
    }

    @Test("Capture finds a named control item under the identity the walk gave it", arguments: ControlItemIdentifier.allCases)
    func captureMatchesNamedItem(identifier: ControlItemIdentifier) {
        let labels = walkedLabels(identifier, dividerTitle: "|")
        let identity = AXGeometryCatalog.identityTitle(
            namespace: .thaw,
            attributes: .init(
                identifier: labels.identifier,
                title: labels.axTitle,
                accessibilityDescription: labels.accessibilityDescription
            ),
            descendants: []
        )
        #expect(identity == identifier.rawValue)
    }
}
