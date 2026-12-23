//
//  WorkshopLibraryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Workshop library")
struct WorkshopLibraryTests {
    private typealias Fixture = WorkshopFixture

    private let content = Fixture.content()
    private let order = (0 ..< 10).map(String.init)

    @Test("Always Hidden is a filter only while the bar has the section")
    func filters() {
        #expect(WorkshopFilter.offered(for: [.visible, .hidden]) == [.all, .visible, .hidden])
        #expect(WorkshopFilter.offered(for: MenuBarSectionName.allCases) == WorkshopFilter.allCases)
    }

    @Test("The library sorts by name, keeps the filtered section's apps where the stage draws them, and narrows to a search")
    func apps() {
        let names = { (filter: WorkshopFilter, sections: [String: MenuBarSectionName], query: String) in
            WorkshopLibrary.apps(in: content, sections: sections, filter: filter, query: query).map(\.name)
        }
        #expect(names(.all, [:], "") == ["Alpha", "Beta", "Clock", "Gamma", "Timer"])
        #expect(names(.hidden, [:], "") == ["Beta", "Gamma"])
        #expect(names(.hidden, [Fixture.id(Fixture.alpha): .hidden], "") == ["Alpha", "Beta", "Gamma"])
        #expect(names(.all, [:], "Tim") == ["Timer"])
    }

    @Test("By menu bar order the library runs as the bar does, Always Hidden to Visible, with apps the bar lacks last by name")
    func position() {
        let barOrder = [Fixture.beta, Fixture.gamma, Fixture.timer, Fixture.alpha].map(Fixture.id)
        let names = WorkshopLibrary.apps(in: content, sections: [:], filter: .all, query: "", sort: .position, barOrder: barOrder).map(\.name)
        #expect(names == ["Beta", "Gamma", "Timer", "Alpha", "Clock"])
    }

    @Test("Each pill counts the apps it would show with the search typed, where the stage draws them")
    func counts() {
        #expect(WorkshopLibrary.counts(in: content, sections: [:], query: "") == [.all: 5, .visible: 3, .hidden: 2])
        #expect(WorkshopLibrary.counts(in: content, sections: [Fixture.id(Fixture.alpha): .hidden], query: "") == [.all: 5, .visible: 2, .hidden: 3])
        #expect(WorkshopLibrary.counts(in: content, sections: [:], query: "Tim") == [.all: 1, .visible: 1])
    }

    @Test("Command-A takes every app shown and keeps the lead on one of them; Escape's clear empties it")
    func selectAll() {
        var selection = WorkshopSelection()
        selection.click("3", command: false, shift: false, in: order)
        selection.selectAll(Array(order.prefix(5)))
        #expect(selection.ids == ["0", "1", "2", "3", "4"])
        #expect(selection.lead == "3")
        selection.selectAll(["7", "8"])
        #expect(selection.lead == "7")
        selection.clear()
        #expect(selection.isEmpty)
    }

    @Test("A context menu acts on the whole selection when its app is in it, else on its app, offering every section one can go to")
    func contextMenu() throws {
        let (alpha, beta, clock) = try (Fixture.app(Fixture.alpha), Fixture.app(Fixture.beta), Fixture.app(Fixture.clock))
        var selection = WorkshopSelection()
        let ids = content.apps.map(\.id)
        selection.click(alpha.id, command: false, shift: false, in: ids)
        selection.click(beta.id, command: true, shift: false, in: ids)
        #expect(selection.subject(for: beta, in: content.apps).map(\.id) == [alpha.id, beta.id])
        #expect(selection.subject(for: clock, in: content.apps) == [clock])
        #expect(WorkshopLibrary.targets(for: [alpha]) == [.hidden])
        #expect(WorkshopLibrary.targets(for: [alpha, beta]) == [.visible, .hidden])
        #expect(WorkshopLibrary.targets(for: [clock]).isEmpty)
    }

    @Test("A right click on an app in the library that isn't chosen chooses it; on a chosen one or on the stage it changes nothing")
    func secondaryClick() {
        let model = Fixture.Source().model()
        let (alpha, beta) = (Fixture.id(Fixture.alpha), Fixture.id(Fixture.beta))
        model.pointerEntered(beta, in: .stage)
        model.secondaryClick()
        #expect(model.selection.isEmpty)
        model.pointerEntered(beta, in: .library)
        model.secondaryClick()
        #expect(model.selection.ids == [beta])
        model.selection.click(alpha, command: true, shift: false, in: model.libraryApps.map(\.id))
        model.secondaryClick()
        #expect(model.selection.ids == [alpha, beta])
    }

    @Test("Fixed cells fill the width from the leading edge", arguments: [(0.0, 1), (80, 1), (168, 2), (400, 4)] as [(CGFloat, Int)])
    func columns(width: CGFloat, columns: Int) {
        #expect(WorkshopLibrary.columns(fitting: width) == columns)
    }

    @Test("A click picks one app, Command adds or takes one away, and Shift adds the run from the app last picked")
    func clicks() {
        var selection = WorkshopSelection()
        selection.click("1", command: false, shift: false, in: order)
        selection.click("3", command: true, shift: false, in: order)
        #expect(selection.ids == ["1", "3"])
        selection.click("5", command: false, shift: true, in: order)
        #expect(selection.ids == ["1", "3", "4", "5"])
        selection.click("3", command: true, shift: false, in: order)
        #expect(selection.ids == ["1", "4", "5"])
        selection.click("7", command: false, shift: false, in: order)
        #expect(selection.ids == ["7"])
        #expect(selection.lead == "7")
    }

    @Test("Arrows step along a row and a row at a time, stopping at the edges, and Shift extends")
    func steps() {
        var selection = WorkshopSelection()
        let walk: [(WorkshopSelection.Step, String)] = [(.right, "0"), (.down, "4"), (.right, "5"), (.up, "1"), (.left, "0"), (.left, "0"), (.down, "4"), (.down, "8"), (.down, "8")]
        for (step, lead) in walk {
            selection.step(step, columns: 4, extending: false, in: order)
            #expect(selection.ids == [lead], "\(step) lands on \(lead)")
        }
        selection.step(.right, columns: 4, extending: true, in: order)
        #expect(selection.ids == ["8", "9"])
        selection.step(.up, columns: 4, extending: false, in: [])
        #expect(selection.lead == "9")
    }

    @Test("Apps that are gone leave the selection")
    func keep() {
        var selection = WorkshopSelection()
        selection.click("1", command: false, shift: false, in: order)
        selection.click("2", command: true, shift: false, in: order)
        selection.keep(only: ["1"])
        #expect(selection.ids == ["1"])
        #expect(selection.lead == nil)
    }

    @Test("A drag carries the selection it starts on without the apps macOS keeps in place, or just its own app")
    func carried() throws {
        let alpha = try Fixture.app(Fixture.alpha)
        let clock = try Fixture.app(Fixture.clock)
        let timer = try Fixture.app(Fixture.timer)
        var selection = WorkshopSelection()
        selection.click(alpha.id, command: false, shift: false, in: content.apps.map(\.id))
        selection.click(clock.id, command: true, shift: false, in: content.apps.map(\.id))
        #expect(selection.chosen(in: content.apps) == [alpha, clock])
        #expect(selection.carried(by: alpha, in: content.apps) == [alpha])
        #expect(selection.carried(by: timer, in: content.apps) == [timer])
        #expect(selection.carried(by: clock, in: content.apps).isEmpty)
    }
}
