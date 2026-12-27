//
//  MenuBarClickRereadTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

@Suite("App menu reads after a click")
struct MenuBarClickRereadTests {
    private var reread = MenuBarClickReread()

    private mutating func click(_ window: Int64, from start: CGPoint = .zero, to end: CGPoint? = nil) -> Bool {
        reread.pressed(at: start, in: window)
        return reread.needsReadOnRelease(at: end ?? start)
    }

    @Test("Only the first of several clicks in one window reads the menus")
    mutating func sameWindow() {
        let reads = [click(7), click(7), click(7), click(9), click(7)]
        #expect(reads == [true, false, false, true, true])
    }

    @Test("A drag reads them again, a slip of the pointer does not")
    mutating func drag() {
        _ = click(7)
        let slipped = click(7, to: CGPoint(x: 2, y: 2))
        let dragged = click(7, to: CGPoint(x: 40, y: 0))
        #expect(!slipped && dragged)
    }

    @Test("A click whose window or press is unknown reads them")
    mutating func unknown() {
        let reads = [click(0), click(0), reread.needsReadOnRelease(at: .zero)]
        #expect(reads == [true, true, true])
    }

    @Test("Mouse events carry the window and place of the click")
    mutating func events() throws {
        func event(_ type: CGEventType) throws -> NSEvent {
            let event = try #require(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: .left))
            event.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: 7)
            return try #require(NSEvent(cgEvent: event))
        }
        var reads = [Bool]()
        for type in [CGEventType.leftMouseDown, .leftMouseUp, .leftMouseDown, .leftMouseUp] {
            try reads.append(reread.needsRead(after: event(type)))
        }
        #expect(reads == [false, true, false, false])
    }
}
