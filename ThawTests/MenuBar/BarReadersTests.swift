//
//  BarReadersTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Accessibility
import Testing
@testable import Thaw

@MainActor
@Suite("Assistive features that need the real menu bar")
struct BarReadersTests {
    private func readers(voiceOver: Bool = false, switchControl: Bool = false) -> BarReaders {
        var readers = BarReaders()
        readers.isVoiceOverOn = { voiceOver }
        readers.isSwitchControlOn = { switchControl }
        return readers
    }

    @Test("VoiceOver and Switch Control count as soon as they are on")
    func switches() {
        #expect(!readers().areInUse())
        #expect(readers(voiceOver: true).areInUse())
        #expect(readers(switchControl: true).areInUse())
        var isOn = false
        var late = readers()
        late.isVoiceOverOn = { isOn }
        #expect(!late.areInUse())
        isOn = true
        #expect(late.areInUse(), "asked anew each time, so one that starts under a cover is noticed")
    }

    @Test("Voice Control and Full Keyboard Access count for a while after they read the Thaw Bar", arguments: [
        AccessibilityTechnology.voiceControl, .fullKeyboardAccess,
    ])
    func readings(technology: AccessibilityTechnology) {
        var readers = readers()
        let now = ContinuousClock.now
        readers.noteRead(by: technology, at: now)
        #expect(readers.areInUse(at: now))
        #expect(!readers.areInUse(at: now + BarReaders.memory))
    }

    @Test("Automation and Zoom leave the cover alone", arguments: [AccessibilityTechnology.automation, .zoom, .hoverText])
    func others(technology: AccessibilityTechnology) {
        var readers = readers()
        readers.noteRead(by: technology)
        #expect(!readers.areInUse())
    }
}
