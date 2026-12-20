//
//  WorkshopBarTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@Suite("Workshop bar")
struct WorkshopBarTests {
    private static let stageWidth: CGFloat = 400
    private static let rows = [
        WorkshopRow(section: .hidden, ids: ["Beta", "Gamma"]),
        WorkshopRow(section: .visible, ids: ["Alpha", "Timer", "Clock"]),
    ]
    private static let widths: [String: CGFloat] = ["Alpha": 30, "Timer": 40, "Clock": 50, "Beta": 20, "Gamma": 24]

    private func bar(reveal: WorkshopReveal = .hidden, stageWidth: CGFloat = Self.stageWidth) -> WorkshopBar {
        WorkshopBar(rows: Self.rows, widths: Self.widths, reveal: reveal, stageWidth: stageWidth)
    }

    @Test("At rest the bar shows Visible's apps at their widths, ending at its trailing inset")
    func collapsed() {
        let bar = bar(reveal: .collapsed)
        #expect(bar.entries.map(\.id) == ["Alpha", "Timer", "Clock"])
        #expect(bar.entries.map(\.minX) == [272, 302, 342])
        #expect(bar.entries.last.map { $0.minX + $0.width } == Self.stageWidth - WorkshopBar.trailingInset)
    }

    @Test("Revealed, Hidden's apps come in on the leading side, its run ending where Visible's begins")
    func revealed() {
        let bar = bar()
        #expect(bar.sections == [.hidden, .visible])
        #expect(bar.entries.map(\.id) == ["Beta", "Gamma", "Alpha", "Timer", "Clock"])
        #expect(bar.span(of: .hidden) == 228 ... 272)
        #expect(bar.span(of: .visible) == 272 ... 392)
        #expect(bar.span(of: .alwaysHidden) == nil)
    }

    @Test("An item with no width takes a stand-in's")
    func fallbackWidth() {
        let bar = WorkshopBar(rows: [WorkshopRow(section: .visible, ids: ["Blank"])], widths: [:], reveal: .collapsed, stageWidth: 100)
        #expect(bar.entries.map(\.width) == [WorkshopBar.fallbackWidth])
    }

    @Test("A bar wider than the stage scrolls from its trailing end and doesn't fade; otherwise the fade stops short of its apps")
    func scrollAndFade() {
        let narrow = bar(stageWidth: 100)
        #expect(narrow.scrolls)
        #expect(narrow.contentWidth == WorkshopBar.leadingRoom + 164 + WorkshopBar.trailingInset)
        #expect(narrow.fadeWidth == 0)

        #expect(bar(reveal: .collapsed).fadeWidth == Self.stageWidth * WorkshopBar.fadeShare)
        // At rest on a 200 pt stage the apps start at 72, so the fade ends 16 pt before them.
        #expect(bar(reveal: .collapsed, stageWidth: 200).fadeWidth == 56)
    }

    @Test("The stage draws the least that shows every section asked for", arguments: [
        ([MenuBarSectionName.visible], WorkshopReveal.collapsed),
        ([.visible, .hidden], .hidden),
        ([.visible, .alwaysHidden], .alwaysHidden),
    ] as [([MenuBarSectionName], WorkshopReveal)])
    func showing(sections: [MenuBarSectionName], reveal: WorkshopReveal) {
        #expect(WorkshopReveal.showing(Set(sections)) == reveal)
    }
}
