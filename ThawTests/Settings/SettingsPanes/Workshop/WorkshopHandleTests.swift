//
//  WorkshopHandleTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Workshop handle")
struct WorkshopHandleTests {
    private typealias Fixture = WorkshopFixture

    private let content = Fixture.content()
    private let ids = [Fixture.alpha, Fixture.timer, Fixture.clock, Fixture.beta, Fixture.gamma].map { Fixture.id($0) }

    private func rows(_ handle: WorkshopHandle) -> [MenuBarSectionName: [String]] {
        let rows = handle.rows(WorkshopPending.rows(content.sections, content: content, pending: []))
        return Dictionary(uniqueKeysWithValues: rows.map { ($0.section, $0.ids) })
    }

    @Test("Going right, the handle passes Visible's first apps, which join Hidden's end in one move")
    func right() throws {
        let (alpha, timer, clock, beta, gamma) = (ids[0], ids[1], ids[2], ids[3], ids[4])
        var handle = try Fixture.handle()
        _ = handle.drag(to: 330, at: .now)
        #expect(handle.crossing == [alpha, timer])
        #expect(handle.target == .hidden)
        #expect(rows(handle) == [.hidden: [beta, gamma, alpha, timer], .visible: [clock]])

        let change = try #require(handle.change(in: content))
        #expect(change.command == IconPaneArrange.drop([alpha, timer], before: nil, in: .hidden, content: content))
        #expect(Fixture.moves(change).count == 1)
        #expect(change.pending.map(\.before) == [nil, nil])
    }

    @Test("Going left, Hidden's last apps join Visible's start")
    func left() throws {
        let (alpha, gamma, beta) = (ids[0], ids[4], ids[3])
        var handle = try Fixture.handle()
        _ = handle.drag(to: 250, at: .now)
        #expect(handle.crossing == [gamma])
        #expect(rows(handle)[.hidden] == [beta])
        #expect(rows(handle)[.visible]?.first == gamma)

        let change = try #require(handle.change(in: content))
        #expect(try change.command == IconPaneArrange.drop([gamma], before: Fixture.app(Fixture.alpha), in: .visible, content: content))
        #expect(change.pending == [WorkshopPending(app: gamma, section: .visible, before: alpha)])
    }

    @Test("The handle stops at the far apps, and passes one macOS keeps in place without moving it")
    func bounds() throws {
        let (alpha, timer, clock) = (ids[0], ids[1], ids[2])
        var handle = try Fixture.handle()
        _ = handle.drag(to: 1000, at: .now)
        #expect(handle.x == 368)
        #expect(handle.passed.map(\.id) == [alpha, timer, clock])
        #expect(handle.crossing == [alpha, timer])
        #expect(rows(handle)[.visible] == [clock])

        _ = handle.drag(to: -1000, at: .now)
        #expect(handle.x == 237)
    }

    @Test("Passing taps: a snap when an app changes side, a refusal when none does, and quiet for a tremble or no change")
    func taps() throws {
        var handle = try Fixture.handle()
        let start = ContinuousClock.now
        #expect(handle.drag(to: 290, at: start) == .snap)
        #expect(handle.drag(to: 295, at: start + .milliseconds(10)) == nil)
        #expect(handle.drag(to: 330, at: start + .seconds(1)) == .snap)
        #expect(handle.drag(to: 368, at: start + .seconds(2)) == .refuse)
        #expect(handle.drag(to: 330, at: start + .seconds(2) + .milliseconds(10)) == nil)
    }

    @Test("A handle that passed nothing moves nothing")
    func nothing() throws {
        var handle = try Fixture.handle()
        _ = handle.drag(to: 280, at: .now)
        #expect(handle.change(in: content) == nil)
    }

    @Test("One step moves the handle just past the nearest app that can cross, over any macOS keeps in place, or nowhere")
    func nudge() throws {
        // Alpha's middle is 287 and Gamma's 260.
        let handle = try Fixture.handle()
        #expect(handle.nudge(by: 1) == 288)
        #expect(handle.nudge(by: -1) == 259)

        let past = try Fixture.handle(Fixture.content([.visible: [Fixture.clock, Fixture.alpha], .hidden: []]))
        // Clock runs from 312 to 362 and Alpha from 362 to 392.
        #expect(past.nudge(by: 1) == 378)
        #expect(past.nudge(by: -1) == nil)
    }

    @Test("A nudge moves one app across, and a click on a handle's edge chooses the app under it")
    func nudgeAndClick() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let boundary = try #require(model.bar.boundaries.first)
        model.clickBar(at: boundary.x + 5, modifierFlags: [])
        #expect(model.selection.contains(ids[0]))

        model.nudge(boundary, by: -1)
        #expect(model.shownSections[ids[4]] == .visible)
        await Fixture.turns { !source.undos.isEmpty }
        #expect(source.moves.count == 1)
    }
}
