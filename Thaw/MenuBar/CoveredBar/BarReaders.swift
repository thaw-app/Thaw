//
//  BarReaders.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Accessibility
import AppKit

/// Each reads the items macOS draws at the moment, which beneath a cover are not the ones it shows.
struct BarReaders {
    var isVoiceOverOn: () -> Bool = { NSWorkspace.shared.isVoiceOverEnabled }
    var isSwitchControlOn: () -> Bool = { NSWorkspace.shared.isSwitchControlEnabled }
    private var lastRead: ContinuousClock.Instant?

    /// How long a feature that can't be asked about counts as in use after it read the Thaw Bar.
    static let memory: Duration = .seconds(600)

    init() {}

    /// Voice Control and Full Keyboard Access can only be told by this.
    mutating func noteRead(by technology: AccessibilityTechnology, at now: ContinuousClock.Instant = .now) {
        guard technology == .voiceControl || technology == .fullKeyboardAccess else { return }
        lastRead = now
    }

    func areInUse(at now: ContinuousClock.Instant = .now) -> Bool {
        isVoiceOverOn() || isSwitchControlOn() || lastRead.map { $0.duration(to: now) < Self.memory } ?? false
    }
}
