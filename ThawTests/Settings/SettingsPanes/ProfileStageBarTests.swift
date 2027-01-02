//
//  ProfileStageBarTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// A profile's bar laid out from plain widths: on a 400 pt stage Beta starts at 228, Gamma at 248, Alpha at 272,
/// Timer at 302 and Clock at 342.
@Suite("Profile stage bar")
struct ProfileStageBarTests {
    private static let visible = row(.visible, [("Alpha", 30), ("Timer", 40), ("Clock", 50)])
    private static let hidden = row(.hidden, [("Beta", 20), ("Gamma", 24)])

    private static func row(_ section: MenuBarSectionName, _ items: [(String, CGFloat)]) -> ProfileStageBar.Row {
        ProfileStageBar.Row(section: section, items: items.map { ProfileStageBar.Item(id: $0.0, width: $0.1) })
    }

    @Test("Visible's items sit at their widths, ending at the trailing inset")
    func visibleOnly() {
        let bar = ProfileStageBar(rows: [Self.visible], stageWidth: 400)
        #expect(bar.entries.map(\.id) == ["Alpha", "Timer", "Clock"])
        #expect(bar.entries.map(\.minX) == [272, 302, 342])
        #expect(bar.entries.last.map { $0.minX + $0.width } == 400 - ProfileStageBar.trailingInset)
        #expect(bar.span(of: .hidden) == nil)
    }

    @Test("The hidden sections come in on the leading side, Always Hidden furthest out, whatever order the profile lists them in")
    func hiddenSections() {
        let far = Self.row(.alwaysHidden, [("Delta", 20)])
        let bar = ProfileStageBar(rows: [Self.visible, Self.hidden, far], stageWidth: 400)
        #expect(bar.sections == [.alwaysHidden, .hidden, .visible])
        #expect(bar.entries.map(\.id) == ["Delta", "Beta", "Gamma", "Alpha", "Timer", "Clock"])
        #expect(bar.span(of: .alwaysHidden) == 208 ... 228)
        #expect(bar.span(of: .hidden) == 228 ... 272)
        #expect(bar.span(of: .visible) == 272 ... 392)
    }

    @Test("A bar wider than the stage scrolls from its trailing end and doesn't fade; otherwise the fade stops short of its items")
    func scrollAndFade() {
        let narrow = ProfileStageBar(rows: [Self.visible, Self.hidden], stageWidth: 100)
        #expect(narrow.scrolls)
        #expect(narrow.contentWidth == ProfileStageBar.leadingRoom + 164 + ProfileStageBar.trailingInset)
        #expect(narrow.fadeWidth == 0)

        #expect(ProfileStageBar(rows: [Self.visible], stageWidth: 400).fadeWidth == 400 * ProfileStageBar.fadeShare)
        // On a 200 pt stage the items start at 72, so the fade ends 16 pt before them.
        #expect(ProfileStageBar(rows: [Self.visible], stageWidth: 200).fadeWidth == 56)
    }

    @Test("Section names sit on either side of the boundary they share, and a narrow run pushes the next name left")
    func sectionLabels() {
        #expect(ProfileSectionLabels.minXs(runs: [(.hidden, 228 ... 272), (.visible, 272 ... 392)], widths: [40, 44]) == [226, 278])
        let narrow = ProfileSectionLabels.minXs(runs: [(.alwaysHidden, 100 ... 200), (.hidden, 200 ... 210), (.visible, 210 ... 392)], widths: [70, 44, 40])
        #expect(narrow == [86, 160, 216])
    }
}
