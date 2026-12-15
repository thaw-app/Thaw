//
//  WorkshopStripTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Workshop strip")
struct WorkshopStripTests {
    private typealias Fixture = WorkshopFixture

    private let content = Fixture.content()

    private func strip(_ items: [MenuBarItem], shown: [String: MenuBarSectionName] = [:]) throws -> WorkshopStrip {
        try WorkshopStrip(chosen: items.map { try Fixture.app($0) }, content: content, shown: shown)
    }

    @Test("With nothing chosen the strip counts each section's apps where the stage draws them")
    func summary() throws {
        #expect(try strip([]) == .summary([.init(section: .visible, count: 3), .init(section: .hidden, count: 2)]))
        let moved = try strip([], shown: [Fixture.id(Fixture.alpha): .hidden])
        #expect(moved == .summary([.init(section: .visible, count: 2), .init(section: .hidden, count: 3)]))
    }

    @Test("One app gets its choice, one macOS keeps in place its reason, and several one choice for all")
    func chosen() throws {
        let alpha = try Fixture.app(Fixture.alpha)
        let beta = try Fixture.app(Fixture.beta)
        #expect(try strip([Fixture.alpha]) == .one(alpha, WorkshopChoice(apps: [alpha], sections: content.sections)))
        #expect(try strip([Fixture.clock]) == .locked(Fixture.app(Fixture.clock), reason: "Clock stays"))
        #expect(try strip([Fixture.alpha, Fixture.beta]) == .several(2, WorkshopChoice(apps: [alpha, beta], sections: content.sections)))
        #expect(try strip([Fixture.clock]).choice == nil)
        #expect(try strip([]).choice == nil)
    }

    @Test("Visibility shows the section the chosen apps are drawn in, none while they differ, and moves only the apps that can go")
    func choice() throws {
        let alpha = try Fixture.app(Fixture.alpha)
        let clock = try Fixture.app(Fixture.clock)
        let beta = try Fixture.app(Fixture.beta)
        let showing = WorkshopChoice(apps: [alpha, clock], sections: content.sections)
        #expect(showing.shared == .visible)
        #expect(showing.neighbour(1) == .hidden)
        #expect(showing.neighbour(-1) == nil)
        #expect(showing.change(to: .hidden, in: content)?.command == IconPaneArrange.send([alpha], to: .hidden))

        let mixed = WorkshopChoice(apps: [alpha, beta], sections: content.sections)
        #expect(mixed.shared == nil)
        #expect(mixed.neighbour(1) == .visible)
        #expect(WorkshopChoice(apps: [alpha, beta], sections: content.sections, shown: [alpha.id: .hidden]).shared == .hidden)
    }
}
