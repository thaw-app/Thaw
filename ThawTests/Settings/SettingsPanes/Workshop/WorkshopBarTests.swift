//
//  WorkshopBarTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Workshop bar")
struct WorkshopBarTests {
    private typealias Fixture = WorkshopFixture

    private let alpha = Fixture.id(Fixture.alpha)
    private let timer = Fixture.id(Fixture.timer)
    private let clock = Fixture.id(Fixture.clock)
    private let beta = Fixture.id(Fixture.beta)
    private let gamma = Fixture.id(Fixture.gamma)

    @Test("At rest the bar shows Visible's apps at their widths, ending at its trailing inset")
    func collapsed() {
        let bar = Fixture.bar(reveal: .collapsed)
        #expect(bar.entries.map(\.id) == [alpha, timer, clock])
        #expect(bar.entries.map(\.minX) == [272, 302, 342])
        #expect(bar.entries.last.map { $0.minX + $0.width } == Fixture.stageWidth - WorkshopBar.trailingInset)
        #expect(bar.boundaries.isEmpty)
    }

    @Test("Revealed, Hidden's apps come in on the leading side, veiled up to a handle where Visible begins")
    func revealed() {
        let bar = Fixture.bar(reveal: .hidden)
        #expect(bar.entries.map(\.id) == [beta, gamma, alpha, timer, clock])
        #expect(bar.boundaries == [WorkshopBar.Boundary(left: .hidden, right: .visible, x: 272)])
        #expect(bar.span(of: .hidden) == 228 ... 272)
    }

    @Test("Always Hidden comes in further out, with a handle of its own and a handle's width of run even while it is empty")
    func alwaysHidden() {
        var bar = Fixture.bar
        bar[.alwaysHidden] = []
        let drawn = Fixture.bar(Fixture.content(bar), reveal: .alwaysHidden)
        #expect(drawn.sections == [.alwaysHidden, .hidden, .visible])
        #expect(drawn.boundaries.map(\.x) == [228, 272])
        #expect(drawn.span(of: .alwaysHidden) == 228 - WorkshopBar.emptyRun ... 228)
    }

    @Test("A carried app keeps its place with no width, and the bar opens a gap where it would land")
    func gap() {
        let bar = Fixture.bar(
            reveal: .collapsed,
            carried: [alpha],
            gap: WorkshopBar.Gap(slot: WorkshopBar.Slot(section: .visible, before: clock), width: 30)
        )
        #expect(bar.entries.map(\.width) == [0, 40, 50])
        #expect(bar.gapMinX == 312)
        #expect(bar.entries.map(\.minX) == [272, 272, 342])
    }

    @Test("A bar wider than the stage scrolls from its trailing end and doesn't fade; otherwise the fade stops short of its apps")
    func scrollAndFade() {
        let narrow = Fixture.bar(stageWidth: 100)
        #expect(narrow.scrolls)
        #expect(narrow.contentWidth == WorkshopBar.leadingRoom + 164 + WorkshopBar.trailingInset)
        #expect(narrow.fadeWidth == 0)

        #expect(Fixture.bar(reveal: .collapsed).fadeWidth == Fixture.stageWidth * WorkshopBar.fadeShare)
        // At rest on a 200 pt stage the apps start at 72, so the fade ends 16 pt before them.
        #expect(Fixture.bar(reveal: .collapsed, stageWidth: 200).fadeWidth == 56)
    }

    @Test("A drop lands in the section under the pointer, before the first app past it", arguments: [
        (290.0, MenuBarSectionName.visible, "Timer"),
        (395, .visible, nil),
        (250, .hidden, "Gamma"),
        (266, .hidden, nil),
        (10, .hidden, "Beta"),
    ] as [(CGFloat, MenuBarSectionName, String?)])
    func slot(x: CGFloat, section: MenuBarSectionName, before: String?) {
        let id = before.map { Fixture.id(ItemsFixture.item($0)) }
        #expect(Fixture.bar().slot(at: x) == WorkshopBar.Slot(section: section, before: id))
    }

    @Test("An empty Hidden keeps its two handles a handle apart, and takes a drop between them or left of them")
    func emptyHidden() {
        var bar = Fixture.bar
        bar[.hidden] = []
        bar[.alwaysHidden] = [ItemsFixture.item("Delta")]
        let drawn = Fixture.bar(Fixture.content(bar), reveal: .alwaysHidden)
        let xs = drawn.boundaries.map(\.x)
        #expect(xs == [272 - WorkshopBar.emptyRun, 272])
        #expect(drawn.slot(at: 260) == WorkshopBar.Slot(section: .hidden, before: nil))
        #expect(drawn.slot(at: 280) == WorkshopBar.Slot(section: .visible, before: alpha))

        bar[.alwaysHidden] = nil
        #expect(Fixture.bar(Fixture.content(bar)).slot(at: 200) == WorkshopBar.Slot(section: .hidden, before: nil))
    }

    @Test("The app under a point is the one drawn there; a carried one takes no room")
    func entryAt() {
        #expect(Fixture.bar().entry(at: 290)?.id == alpha)
        #expect(Fixture.bar().entry(at: 20) == nil)
        // Carried, Alpha sits at 302 with no width, where Timer starts.
        #expect(Fixture.bar(carried: [alpha]).entry(at: 302)?.id == timer)
    }

    @Test("A drop never goes before a carried app, and an app's home is the slot it left")
    func carried() {
        let bar = Fixture.bar(reveal: .collapsed, carried: [timer])
        #expect(bar.slot(at: 335) == WorkshopBar.Slot(section: .visible, before: clock))

        let rows = WorkshopPending.rows([.visible, .hidden], content: Fixture.content(), pending: [])
        #expect(WorkshopBar.slot(of: timer, in: rows, carried: [timer]) == WorkshopBar.Slot(section: .visible, before: clock))
        #expect(WorkshopBar.slot(of: clock, in: rows, carried: [clock]) == WorkshopBar.Slot(section: .visible, before: nil))
    }

    @Test("An app is as wide as its items, with a stand-in for one that reports no width and a cap for a runaway one")
    func width() {
        let blank = ItemsFixture.item("Blank", width: 0)
        let runaway = ItemsFixture.item("Runaway", width: 2000)
        #expect(WorkshopBar.width(of: [Fixture.alpha, Fixture.timer]) == 70)
        #expect(WorkshopBar.width(of: [blank]) == WorkshopBar.fallbackWidth)
        #expect(WorkshopBar.width(of: [runaway]) == WorkshopBar.widestItem)
    }

    @Test("A click on Thaw's icon reveals and folds as the real icon does, Option for Always Hidden while it is on")
    func reveal() {
        #expect(WorkshopReveal.intent(modifierFlags: [], alwaysHiddenEnabled: true) == .toggleSection)
        #expect(WorkshopReveal.intent(modifierFlags: .option, alwaysHiddenEnabled: true) == .toggleAlwaysHidden)
        #expect(WorkshopReveal.intent(modifierFlags: .option, alwaysHiddenEnabled: false) == ControlItem.PrimaryActionIntent.none)

        #expect(WorkshopReveal.collapsed.after(.toggleSection) == .hidden)
        #expect(WorkshopReveal.hidden.after(.toggleSection) == .collapsed)
        #expect(WorkshopReveal.alwaysHidden.after(.toggleSection) == .collapsed)
        #expect(WorkshopReveal.hidden.after(.toggleAlwaysHidden) == .alwaysHidden)
        #expect(WorkshopReveal.alwaysHidden.after(.toggleAlwaysHidden) == .collapsed)
        #expect(WorkshopReveal.collapsed.after(.showAlwaysHidden) == .alwaysHidden)
        #expect(WorkshopReveal.hidden.after(.none) == .hidden)
    }
}
