//
//  MenuBarDragTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import ThawCapture

extension ThawCaptureTests {
    @Test
    func onlyAnEmptyDragImageNeedsAReplacement() throws {
        let empty = try hostingCapture { _ in }
        let faint = try hostingCapture {
            $0.setFillColor(gray: 0, alpha: 0.02)
            $0.fill(CGRect(x: 99, y: 0, width: 1, height: 1))
        }
        let preview = try #require(ScreenCapture.DragPreview(windowID: 41, image: faint.image))
        #expect(preview == .visible)
        #expect(ScreenCapture.DragPreview(windowID: 42, image: empty.image) == .empty(42))
    }

    @Test
    func dragSourceIncludesOnlyThePressedSeatOnAnOffsetRetinaDisplay() throws {
        let strip = try hostingCapture {
            $0.fill(CGRect(x: 10, y: 1, width: 6, height: 8))
            $0.fill(CGRect(x: 50, y: 1, width: 10, height: 8))
        }
        let host = ScreenCapture.MenuBarHostingCapture(
            image: strip.image, windowFrame: CGRect(x: -50, y: 30, width: 50, height: 5), scale: 2
        )
        let seat = CGRect(x: -30, y: 30, width: 15, height: 5)
        let source = try #require(host.dragSource(in: seat))
        #expect(source.image.width == 30)
        #expect(source.visibleItemBounds(on: seat, menuEnd: seat.minX, notch: nil) == [
            CGRect(x: -25, y: 30, width: 5, height: 5),
        ])
        #expect(host.dragSource(in: seat.offsetBy(dx: 20, dy: 0)) == nil)
    }
}
