//
//  TestEvents.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing

/// Builders for the events tests send to views and panels. A window number of 0 is no window.
enum TestEvents {
    static func mouse(
        _ type: NSEvent.EventType,
        at location: NSPoint = .zero,
        window: Int = 0,
        flags: NSEvent.ModifierFlags = [],
        clicks: Int = 1,
        timestamp: TimeInterval = 0
    ) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: location, modifierFlags: flags, timestamp: timestamp, windowNumber: window,
            context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
        ))
    }

    /// The pointer entering or leaving a tracking area.
    static func crossing(_ type: NSEvent.EventType, at location: NSPoint = .zero, window: Int) throws -> NSEvent {
        try #require(NSEvent.enterExitEvent(
            with: type, location: location, modifierFlags: [], timestamp: 0, windowNumber: window,
            context: nil, eventNumber: 0, trackingNumber: 0, userData: nil
        ))
    }

    static func key(
        _ code: UInt16,
        _ characters: String = "",
        type: NSEvent.EventType = .keyDown,
        window: Int = 0,
        flags: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window,
            context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
        ))
    }
}
