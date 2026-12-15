//
//  WorkshopDragTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Workshop drag")
struct WorkshopDragTests {
    private typealias Fixture = WorkshopFixture
    private typealias Slot = WorkshopBar.Slot

    private let content = Fixture.content()
    private let stage = CGRect(x: 0, y: 0, width: Fixture.stageWidth, height: WorkshopStage.height)

    private func drag(_ items: [MenuBarItem], from origin: WorkshopDrag.Origin = .library, home: Slot? = nil, to target: WorkshopDrag.Target = .none) throws -> WorkshopDrag {
        var drag = try WorkshopDrag(apps: items.map { try Fixture.app($0) }, origin: origin, home: home, width: 30, location: .zero)
        drag.target = target
        return drag
    }

    private func target(_ point: CGPoint, from origin: WorkshopDrag.Origin) -> WorkshopDrag.Target {
        WorkshopDrag.target(at: point, stage: stage, barHeight: 24, barMinX: 0, bar: Fixture.bar(), origin: origin)
    }

    @Test("On the bar's band the target is a slot; below it, inside the stage, a stage app goes off the bar; anywhere else nowhere")
    func targets() {
        let onBar = WorkshopDrag.Target.bar(Slot(section: .visible, before: Fixture.id(Fixture.timer)))
        #expect(target(CGPoint(x: 290, y: 10), from: .library) == onBar)
        #expect(target(CGPoint(x: 290, y: 24 + WorkshopDrag.reach), from: .library) == onBar)
        #expect(target(CGPoint(x: 290, y: 80), from: .stage) == .hide)
        #expect(target(CGPoint(x: 290, y: 80), from: .library) == .none)
        #expect(target(CGPoint(x: 500, y: 10), from: .library) == .none)
        #expect(target(CGPoint(x: 290, y: -20), from: .stage) == .none)
        #expect(target(CGPoint(x: 290, y: WorkshopStage.height + 20), from: .stage) == .none)
        #expect(target(CGPoint(x: Fixture.stageWidth + 20, y: 80), from: .stage) == .none)
    }

    @Test("A target takes the apps the pane would drop there, and off the bar takes only Visible ones")
    func accepts() throws {
        let visible = WorkshopDrag.Target.bar(Slot(section: .visible, before: nil))
        #expect(try drag([Fixture.clock]).accepts(visible) == false)
        #expect(try drag([Fixture.clock]).accepts(.hide) == false)
        #expect(try drag([Fixture.alpha]).accepts(.hide))
        #expect(try drag([Fixture.beta]).accepts(.hide) == false)
        #expect(try drag([Fixture.beta]).accepts(visible))
        #expect(try drag([Fixture.beta]).accepts(.none) == false)
    }

    @Test("The bar or the tray makes room where the apps land, keeps a refused stage app's place, and closes up behind one going off it")
    func gap() throws {
        let home = Slot(section: .visible, before: Fixture.id(Fixture.timer))
        let hidden = Slot(section: .hidden, before: nil)
        #expect(try drag([Fixture.alpha], from: .stage, home: home, to: .bar(hidden)).gap == WorkshopBar.Gap(slot: hidden, width: 30))
        #expect(try drag([Fixture.alpha], from: .stage, home: home, to: .collection(hidden)).gap == WorkshopBar.Gap(slot: hidden, width: 30))
        #expect(try drag([Fixture.clock], from: .stage, home: home, to: .bar(hidden)).gap?.slot == home)
        #expect(try drag([Fixture.alpha], from: .stage, home: home, to: .hide).gap == nil)
        #expect(try drag([Fixture.beta], to: .none).gap == nil)
    }

    @Test("A drop moves the apps before the app at the slot, and draws them there until the bar shows them")
    func drop() throws {
        let timer = try Fixture.app(Fixture.timer)
        let slot = Slot(section: .visible, before: timer.id)
        let carried = try drag([Fixture.beta, Fixture.gamma], to: .bar(slot))
        let change = try #require(carried.change(in: content))
        let ids = [Fixture.beta, Fixture.gamma].map(Fixture.id)
        #expect(change.command == IconPaneArrange.drop(ids, before: timer, in: .visible, content: content))
        #expect(change.pending == ids.map { WorkshopPending(app: $0, section: .visible, before: timer.id) })
    }

    @Test("A drop back where the app sat, or nowhere, makes no move")
    func noMove() throws {
        let home = Slot(section: .visible, before: Fixture.id(Fixture.timer))
        #expect(try drag([Fixture.alpha], from: .stage, home: home, to: .bar(home)).change(in: content) == nil)
        #expect(try drag([Fixture.alpha], to: .none).change(in: content) == nil)
    }

    @Test("Off the bar, the Visible apps carried go to Hidden's end")
    func hide() throws {
        let alpha = try Fixture.app(Fixture.alpha)
        let carried = try drag([Fixture.alpha, Fixture.beta], from: .stage, to: .hide)
        let change = try #require(carried.change(in: content))
        #expect(change.command == IconPaneArrange.send([alpha], to: .hidden))
        #expect(change.pending == [WorkshopPending(app: alpha.id, section: .hidden, before: nil)])
    }

    @Test("Apps shown are drawn at Visible's start, as the move puts them")
    func show() throws {
        let beta = try Fixture.app(Fixture.beta)
        let clock = try Fixture.app(Fixture.clock)
        let change = try #require(WorkshopChange.send([beta], to: .visible, in: content))
        #expect(change.pending == [WorkshopPending(app: beta.id, section: .visible, before: Fixture.id(Fixture.alpha))])
        #expect(WorkshopChange.send([clock], to: .hidden, in: content) == nil)
    }
}
