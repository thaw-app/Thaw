//
//  MenuBarItemAXProvider+BarEntries.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import PlatformRuntimeKit
import ThawAXCore

public nonisolated extension MenuBarItemAXProvider {
    /// What MenuBarAgent draws on the display with these bounds, or nil when it cannot be read.
    static func barEntries(on displayBounds: CGRect) -> [MenuBarAgentWindow.Entry]? {
        MenuBarReading.read(on: displayBounds).map(entries(of:))
    }

    static func entries(of reading: MenuBarReading) -> [MenuBarAgentWindow.Entry] {
        reading.slots.map { slot in
            MenuBarAgentWindow.Entry(
                resolvedOwnerPID: slot.ownerPID,
                agentPID: reading.hostPID,
                frame: slot.frame,
                agentIdentifier: slot.identifier
            )
        }
    }
}
