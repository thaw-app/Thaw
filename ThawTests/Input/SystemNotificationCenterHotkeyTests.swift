//
//  SystemNotificationCenterHotkeyTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import Testing
@testable import Thaw

/// Tests for matching a key event against the system's notification-center
/// shortcut.
@Suite("Notification Center hotkey matching")
struct SystemNotificationCenterHotkeyTests {
    private let hotkey = SystemNotificationCenterHotkey(
        keyCode: 45,
        flags: [.maskControl, .maskAlternate]
    )

    @Test(
        "Only the exact key and tracked modifiers match",
        arguments: [
            (45, [.maskControl, .maskAlternate], true),
            // Caps Lock is not tracked.
            (45, [.maskControl, .maskAlternate, .maskAlphaShift], true),
            (46, [.maskControl, .maskAlternate], false),
            (45, [.maskControl], false),
            (45, [.maskControl, .maskAlternate, .maskCommand], false),
            (45, [.maskControl, .maskAlternate, .maskSecondaryFn], false),
        ] as [(CGKeyCode, CGEventFlags, Bool)]
    )
    func matching(keyCode: CGKeyCode, flags: CGEventFlags, expected: Bool) {
        #expect(hotkey.matches(keyCode: keyCode, flags: flags) == expected)
    }

    @Test("Missing preferences use Fn-N without taking over the bare Globe key")
    func systemDefault() throws {
        let shortcut = try #require(SystemNotificationCenterHotkey.configured(from: [:]))
        #expect(shortcut.matches(keyCode: 45, flags: [.maskSecondaryFn]))
        #expect(!shortcut.matches(keyCode: 63, flags: [.maskSecondaryFn]))
        #expect(!shortcut.matches(keyCode: 45, flags: []))
        #expect(!shortcut.matches(keyCode: 45, flags: [.maskSecondaryFn, .maskShift]))
    }

    @Test("A custom shortcut keeps Fn-N available too")
    func customAndDefaultShortcuts() {
        let flags = CGEventFlags([.maskControl, .maskAlternate]).rawValue
        let table: [String: Any] = ["163": ["enabled": true, "value": ["parameters": [UInt64(110), 45, flags]]]]
        #expect(SystemNotificationCenterHotkey.shortcuts(from: table) == [hotkey, .systemDefault])
        #expect(SystemNotificationCenterHotkey.shortcuts(from: [:]) == [.systemDefault])
        #expect(SystemNotificationCenterHotkey.shortcuts(from: ["163": ["enabled": false]]).isEmpty)
    }

    @Test("An explicitly disabled shortcut stays disabled")
    func disabledShortcut() {
        #expect(SystemNotificationCenterHotkey.configured(from: ["163": ["enabled": false]]) == nil)
    }

    @Test("Unassigned and out-of-range key codes are not replayed", arguments: [-1, 65535, 65536])
    func invalidKeyCode(keyCode: Int) {
        let table: [String: Any] = ["163": ["enabled": true, "value": ["parameters": [0, keyCode, 0]]]]
        #expect(SystemNotificationCenterHotkey.configured(from: table) == nil)
    }

    @Test("Preferences preserve the configured Fn modifier")
    func configuredFunctionModifier() throws {
        let flags = CGEventFlags.maskSecondaryFn.rawValue
        let table: [String: Any] = ["163": ["enabled": true, "value": ["parameters": [UInt64(110), 45, flags]]]]
        let shortcut = try #require(SystemNotificationCenterHotkey.configured(from: table))
        #expect(shortcut == .systemDefault)
    }

    @Test("An enabled flag stored as a number other than one still counts as enabled")
    func numericEnabledFlag() {
        let flags = CGEventFlags([.maskControl, .maskAlternate]).rawValue
        let table: [String: Any] = [
            "163": ["enabled": NSNumber(value: 2), "value": ["parameters": [UInt64(110), 45, flags]]],
        ]
        #expect(SystemNotificationCenterHotkey.configured(from: table) == hotkey)
    }

    @Test("A key event matches by its key code and tracked flags")
    func matchesKeyEvent() throws {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 45, keyDown: true))
        event.flags = [.maskControl, .maskAlternate, .maskAlphaShift]
        #expect(hotkey.matches(event))
        event.flags = [.maskControl]
        #expect(!hotkey.matches(event))
        let other = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 46, keyDown: true))
        other.flags = [.maskControl, .maskAlternate]
        #expect(!hotkey.matches(other))
    }
}
