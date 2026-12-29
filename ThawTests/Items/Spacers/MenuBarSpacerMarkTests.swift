//
//  MenuBarSpacerMarkTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw
import ThawUI

/// What a spacer's mark draws and how it is stored. The images are drawn into bitmaps; no spacer is put in the menu bar.
@MainActor
@Suite("Spacer marks")
struct MenuBarSpacerMarkTests {
    private static let red = ThawColor(cgColor: CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
    private nonisolated static let marks = MenuBarSpacer.Mark.allCases.filter { $0 != .empty && $0 != .text }

    private func stored(_ spacer: MenuBarSpacer) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(spacer)) as? [String: Any])
    }

    private func decode(_ fields: [String: Any]) throws -> MenuBarSpacer {
        try JSONDecoder().decode(MenuBarSpacer.self, from: JSONSerialization.data(withJSONObject: fields))
    }

    private func alpha(of spacer: MenuBarSpacer, atX x: CGFloat) throws -> CGFloat {
        try TestImages.color(of: spacer.image, at: CGPoint(x: x, y: 8)).alphaComponent
    }

    @Test("A spacer saved before marks existed keeps its width and color and shows none")
    func savedBeforeMarks() throws {
        let saved = MenuBarSpacer(width: 64, color: Self.red)
        var fields = try stored(saved)
        fields["mark"] = nil
        fields["text"] = nil
        #expect(try decode(fields) == saved)
    }

    @Test("A mark from a newer Thaw reads as none, keeping the spacer")
    func unknownMark() throws {
        let saved = MenuBarSpacer(width: 64, mark: .star)
        var fields = try stored(saved)
        fields["mark"] = "rainbow"
        let loaded = try decode(fields)
        #expect(loaded.id == saved.id)
        #expect(loaded.mark == .empty)
    }

    @Test("A mark is saved and read back", arguments: MenuBarSpacer.Mark.allCases)
    func roundTrips(mark: MenuBarSpacer.Mark) throws {
        let saved = MenuBarSpacer(width: 52, mark: mark)
        #expect(try decode(stored(saved)) == saved)
    }

    @Test("Every mark draws in the spacer's middle and leaves its edges clear", arguments: marks)
    func drawsInTheMiddle(mark: MenuBarSpacer.Mark) throws {
        let spacer = MenuBarSpacer(mark: mark)
        #expect(try alpha(of: spacer, atX: spacer.width / 2) > 0.5)
        #expect(try alpha(of: spacer, atX: 2) == 0)
        #expect(try alpha(of: spacer, atX: spacer.width - 2) == 0)
    }

    @Test("Every mark still shows on the narrowest spacer", arguments: marks)
    func fitsTheNarrowestSpacer(mark: MenuBarSpacer.Mark) throws {
        let spacer = MenuBarSpacer(width: MenuBarSpacer.minWidth, mark: mark)
        #expect(try alpha(of: spacer, atX: spacer.width / 2) > 0.5)
    }

    @Test("A mark takes the menu bar's ink unless it has a visible color, and is drawn in that color when it does")
    func ink() throws {
        let clear = ThawColor(cgColor: CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 0))
        #expect(MenuBarSpacer(mark: .dot).image.isTemplate)
        #expect(MenuBarSpacer(color: clear, mark: .dot).image.isTemplate)

        let colored = MenuBarSpacer(color: Self.red, mark: .dot)
        #expect(!colored.image.isTemplate)
        let middle = try #require(TestImages.color(of: colored.image, at: CGPoint(x: colored.width / 2, y: 8)).usingColorSpace(.sRGB))
        #expect(middle.redComponent > 0.9 && middle.greenComponent < 0.1)
    }

    @Test("Text widens a spacer too narrow for it, up to the widest one, and is kept under another mark")
    func textWidth() throws {
        #expect(MenuBarSpacer(width: 100, mark: .text, text: "Work").drawnWidth == 100)
        let narrow = MenuBarSpacer(width: MenuBarSpacer.minWidth, mark: .text, text: "Work")
        #expect(narrow.drawnWidth > 25 && narrow.drawnWidth < 60)
        #expect(narrow.image.size.width == narrow.drawnWidth)
        let long = String(repeating: "Work ", count: 40)
        #expect(MenuBarSpacer(mark: .text, text: long).drawnWidth == MenuBarSpacer.maxWidth)

        let kept = MenuBarSpacer(width: 8, mark: .dot, text: "Work")
        #expect(kept.drawnWidth == 8)
        #expect(try decode(stored(kept)) == kept)
    }

    @Test("Text takes the menu bar's ink, but an emoji keeps its colors")
    func textInk() throws {
        #expect(MenuBarSpacer(mark: .text, text: "Room 101").image.isTemplate)
        #expect(!MenuBarSpacer(color: Self.red, mark: .text, text: "Work").image.isTemplate)
        let emoji = MenuBarSpacer(mark: .text, text: "🟥")
        #expect(!emoji.image.isTemplate)
        #expect(!MenuBarSpacer(mark: .text, text: "\u{261D}\u{1F3FD}").image.isTemplate)
        let middle = try #require(TestImages.color(of: emoji.image, at: CGPoint(x: emoji.width / 2, y: 8)).usingColorSpace(.sRGB))
        #expect(middle.redComponent > 0.6 && middle.greenComponent < 0.5)
        #expect(try alpha(of: MenuBarSpacer(mark: .text), atX: 20) == 0)
    }

    @Test("A spacer with no mark stays a clear gap, or a filled one with a color")
    func noMark() throws {
        let clear = MenuBarSpacer()
        #expect(!clear.image.isTemplate)
        #expect(try alpha(of: clear, atX: clear.width / 2) == 0)

        let filled = MenuBarSpacer(color: Self.red)
        #expect(!filled.image.isTemplate)
        #expect(try alpha(of: filled, atX: 2) > 0.5)
    }
}
