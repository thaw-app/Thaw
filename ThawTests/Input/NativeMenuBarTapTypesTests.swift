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
    @Test("The active tap holds only the left button")
    func activeTapTypes() {
        #expect(NativeMenuBarInput.tapTypes == [.leftMouseDown, .leftMouseDragged, .leftMouseUp])
    }

    @Test("Later keys and other buttons are watched by the listening tap")
    func laterInputTypes() {
        #expect(NativeMenuBarInput.laterInputTypes == [.keyDown, .rightMouseDown, .otherMouseDown])
    }
}
