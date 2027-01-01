//
//  NativeMenuBarTapTypesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

@Suite("Native menu bar click tap types")
@MainActor
struct NativeMenuBarTapTypesTests {
    @Test("Drags anywhere on screen skip the filter unless a press is held")
    func filterTypes() {
        #expect(LeftClickTap.clickTypes == [.leftMouseDown, .leftMouseUp])
        #expect(LeftClickTap.heldTypes == [.leftMouseDragged])
    }

    @Test("Later keys and other buttons are watched by the listening tap")
    func laterInputTypes() {
        #expect(NativeMenuBarInput.laterInputTypes == [.keyDown, .rightMouseDown, .otherMouseDown])
    }
}
