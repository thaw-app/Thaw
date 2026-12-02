//
//  ThawBarScreen.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension NSScreen {
    /// The screen's display. Named apart from the app's displayID, so tests that see both find one of each.
    var thawBarDisplayID: CGDirectDisplayID {
        // A guard rather than a force cast, so a broken AppKit contract names itself.
        guard let displayID = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            preconditionFailure("NSScreenNumber missing or not a display ID")
        }
        return displayID
    }
}

/// Where the pointer is, read from a fresh event.
enum ThawBarPointer {
    /// In AppKit coordinates, with the origin at the bottom left of the main screen.
    static var appKitLocation: CGPoint? {
        CGEvent(source: nil)?.unflippedLocation
    }

    /// In Quartz coordinates, with the origin at the top left of the main screen.
    static var quartzLocation: CGPoint? {
        CGEvent(source: nil)?.location
    }
}
