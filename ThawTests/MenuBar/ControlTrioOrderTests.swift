//
//  ControlTrioOrderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// Tests for the cheap "are the controls still Always-Hidden | Hidden |
/// Visible?" question the reveal path asks before it re-lays the structural
/// permutation.
@MainActor
struct ControlTrioOrderTests {
    @Test(
        "the controls are in order only as Always-Hidden | Hidden | Visible, from left to right",
        arguments: [
            (10, 20, 30, true),
            (30, 20, 10, false),
            (10, 30, 20, false),
            (20, 10, 30, false),
            // Without an Always-Hidden divider only Hidden before Visible is required.
            (nil, 20, 30, true),
            (nil, 30, 20, false),
            // The one-pixel tie a reflow leaves behind.
            (20, 20, 20, true),
            // The frames logged right after turning Always Hidden on.
            (1616.5, 1577.5, 1745.5, false),
            // An Always-Hidden divider past the Visible control.
            (1800, 1577.5, 1745.5, false),
        ] as [(CGFloat?, CGFloat, CGFloat, Bool)]
    )
    func canonicalOrder(alwaysHidden: CGFloat?, hidden: CGFloat, visible: CGFloat, inOrder: Bool) {
        #expect(ControlOrderRules.controlTrioInCanonicalOrder(
            alwaysHidden: alwaysHidden.map { control(midX: $0) },
            hidden: control(midX: hidden),
            visible: control(midX: visible)
        ) == inOrder)
    }

    private func control(midX: CGFloat) -> MenuBarItem {
        ItemsFixture.item("control", tag: .hiddenControlItem, x: midX, width: 0, height: 0, ownerPID: 1, sourcePID: 1, isOnScreen: false)
    }
}
