//
//  MenuBarBoundsInclusionTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// Tests for the rule that decides which items occupy menu bar space during
/// click, hover, and scroll hit-testing.
///
/// A revealed hidden item is drawn on the bar, so it must count as occupied
/// space; a concealed one must not swallow clicks aimed at the empty bar
/// behind it.
@Suite("Menu bar bounds inclusion")
struct MenuBarBoundsInclusionTests {
    private static let screens = [
        CGRect(x: 0, y: 0, width: 2560, height: 1440),
        CGRect(x: 2560, y: 290, width: 1710, height: 1107),
    ]

    @Test("A lower display's bar counts as occupied, but concealed and off-bar frames do not")
    func lowerDisplayInclusion() {
        let seated = item(bundle: "com.example.app", title: "Alpha", x: 3600, y: 295)
        let parked = item(bundle: "com.example.app", title: "Alpha", x: 3600, y: 1068)
        #expect(HIDEventManager.shouldIncludeItemInMenuBarBoundsLookup(seated, section: .visible, screens: Self.screens))
        #expect(HIDEventManager.shouldIncludeItemInMenuBarBoundsLookup(seated, section: nil, screens: Self.screens))
        #expect(HIDEventManager.shouldIncludeItemInMenuBarBoundsLookup(seated, section: .hidden, screens: Self.screens))
        let concealedIncluded = HIDEventManager.shouldIncludeItemInMenuBarBoundsLookup(
            seated, section: .hidden, effectivelyConcealed: [canonicalIdentifier(seated)], screens: Self.screens
        )
        #expect(!concealedIncluded)
        #expect(!HIDEventManager.shouldIncludeItemInMenuBarBoundsLookup(parked, section: .visible, screens: Self.screens))
    }

    private func item(
        bundle: String,
        title: String,
        x: CGFloat = 600,
        y: CGFloat = 0,
        width: CGFloat = 24
    ) -> MenuBarItem {
        ItemsFixture.item(title, bundle: bundle, x: x, y: y, width: width)
    }

    private func canonicalIdentifier(_ item: MenuBarItem) -> String {
        MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier)
    }

    @Test(
        "An item on the bar counts as occupied unless it is concealed or its frame is off the bar",
        arguments: [
            ("com.example.app", "Alpha", 0, .visible, false, true),
            ("com.example.app", "Alpha", 0, .hidden, true, false),
            ("com.example.app", "Alpha", 0, .hidden, false, true),
            ("com.example.app", "Alpha", 0, .alwaysHidden, false, true),
            // A system item that cannot be concealed is on the bar whatever its section says.
            ("com.apple.systemuiserver", "Siri", 0, .hidden, true, true),
            // A phantom frame off the menu bar's band.
            ("com.example.app", "Alpha", 1400, .hidden, false, false),
        ] as [(String, String, CGFloat, MenuBarSection.Name, Bool, Bool)]
    )
    func mainDisplayInclusion(
        bundle: String, title: String, y: CGFloat, section: MenuBarSection.Name, isConcealed: Bool, expected: Bool
    ) {
        let item = item(bundle: bundle, title: title, y: y)
        let included = HIDEventManager.shouldIncludeItemInMenuBarBoundsLookup(
            item,
            section: section,
            effectivelyConcealed: isConcealed ? [canonicalIdentifier(item)] : [],
            screens: Self.screens
        )
        #expect(included == expected)
    }
}
