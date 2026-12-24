//
//  MouseMovedEventTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

@Suite("The mouse-moved event that returns the pointer")
struct MouseMovedEventTests {
    @Test("It lands on the point with no modifiers, from a source that holds no local events back")
    func configuredSource() throws {
        let event = try #require(MouseHelpers.mouseMovedEvent(to: CGPoint(x: 400, y: 600)))
        #expect(event.type == .mouseMoved)
        #expect(event.location == CGPoint(x: 400, y: 600))
        #expect(event.flags.isEmpty)
        let source = try #require(MouseHelpers.mouseMovedSource())
        #expect(source.localEventsSuppressionInterval == 0)
        for state in MouseHelpers.suppressionStates {
            #expect(source.getLocalEventsFilterDuringSuppressionState(state) == .permitAllEvents)
        }
    }
}
