//
//  WorkshopModelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Workshop model")
struct WorkshopModelTests {
    private typealias Fixture = WorkshopFixture

    private func hidden(_ model: WorkshopModel) -> [String] {
        model.rows.first { $0.section == .hidden }?.ids ?? []
    }

    @Test("A change is drawn in place at once, goes through the pane's move path, and lands as one undo step")
    func change() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let alpha = try Fixture.app(Fixture.alpha)
        model.send([alpha], to: .hidden)
        #expect(hidden(model).last == alpha.id)

        await Fixture.turns { !source.undos.isEmpty }
        let moves = try #require(IconPaneArrange.send([alpha], to: .hidden)).moves
        #expect(source.moves == [moves])
        #expect(source.undos.map(\.forward) == [moves])
        #expect(source.undos.first?.restoring == IconPaneUndo.restoring(Set(alpha.itemIDs), in: source.content.snapshot))
    }

    @Test("A change the bar refuses goes back, with a refusal tap and no undo")
    func refused() async throws {
        let source = Fixture.Source()
        source.lands = false
        let model = source.model()
        let alpha = try Fixture.app(Fixture.alpha)
        model.send([alpha], to: .hidden)
        await Fixture.turns { model.pending.isEmpty }
        #expect(model.pending.isEmpty)
        #expect(source.undos.isEmpty)
        #expect(source.taps == [.refuse])
    }

    @Test("Once the bar shows a landed change, the stage stops drawing it by hand")
    func shown() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let alpha = try Fixture.app(Fixture.alpha)
        model.send([alpha], to: .hidden)
        await Fixture.turns { !source.undos.isEmpty }
        model.show(Fixture.content([.visible: [Fixture.timer, Fixture.clock], .hidden: [Fixture.beta, Fixture.gamma, Fixture.alpha]]))
        #expect(model.pending.isEmpty)
        #expect(hidden(model).last == alpha.id)
    }

    @Test("The stage opens with every section drawn; Thaw's icon folds and reveals them, Option-click Always Hidden while it is on")
    func reveal() {
        let model = Fixture.Source().model()
        #expect(model.bar.sections == [.hidden, .visible])
        model.clickIcon(modifierFlags: [])
        #expect(model.bar.sections == [.visible])
        model.clickIcon(modifierFlags: .option)
        #expect(model.reveal.shown == .collapsed)
        model.clickIcon(modifierFlags: [])
        #expect(model.bar.sections == [.hidden, .visible])

        var bar = Fixture.bar
        bar[.alwaysHidden] = []
        let withAlwaysHidden = Fixture.Source(Fixture.content(bar)).model()
        #expect(withAlwaysHidden.bar.sections == [.alwaysHidden, .hidden, .visible])
        withAlwaysHidden.clickIcon(modifierFlags: [])
        #expect(withAlwaysHidden.bar.sections == [.visible])
        withAlwaysHidden.clickIcon(modifierFlags: .option)
        #expect(withAlwaysHidden.bar.sections == [.alwaysHidden, .hidden, .visible])
    }

    @Test("A handle dragged across two apps moves both in one move, taps for each, and is one undo step")
    func handle() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let boundary = try #require(model.bar.boundaries.first)
        model.dragHandle(boundary, by: 30)
        model.dragHandle(boundary, by: 58)
        #expect(Array(hidden(model).suffix(2)) == [Fixture.alpha, Fixture.timer].map(Fixture.id))
        model.releaseHandle()
        #expect(model.handle == nil)

        await Fixture.turns { !source.undos.isEmpty }
        #expect(source.moves.count == 1)
        #expect(source.moves.first?.count == 1)
        #expect(source.undos.count == 1)
        #expect(source.taps == [.snap, .snap, .land])
    }

    @Test("A library drag carries the selection onto the bar where the pointer is")
    func libraryDrag() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let beta = try Fixture.app(Fixture.beta)
        let gamma = try Fixture.app(Fixture.gamma)
        let timer = try Fixture.app(Fixture.timer)
        let order = model.libraryApps.map(\.id)
        model.selection.click(beta.id, command: false, shift: false, in: order)
        model.selection.click(gamma.id, command: true, shift: false, in: order)
        model.drag(beta, from: .library, to: CGPoint(x: 290, y: 10))
        #expect(model.drag?.target == .bar(WorkshopBar.Slot(section: .visible, before: timer.id)))
        model.drop()
        #expect(model.drag == nil)

        await Fixture.turns { !source.moves.isEmpty }
        let command = IconPaneArrange.drop([beta.id, gamma.id], before: timer, in: .visible, content: source.content)
        #expect(source.moves.first == IconPaneFixture.moves(command))
    }

    @Test("A stage app dragged down off the bar is hidden; a locked one doesn't lift")
    func stageDrag() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let alpha = try Fixture.app(Fixture.alpha)
        let clock = try Fixture.app(Fixture.clock)
        model.drag(clock, from: .stage, to: CGPoint(x: 360, y: 80))
        #expect(model.drag == nil)

        model.drag(alpha, from: .stage, to: CGPoint(x: 290, y: 80))
        #expect(model.drag?.target == .hide)
        model.drop()
        await Fixture.turns { !source.moves.isEmpty }
        #expect(source.moves.first == IconPaneFixture.moves(IconPaneArrange.send([alpha], to: .hidden)))
    }

    @Test("Delete hides the chosen Visible apps")
    func delete() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let alpha = try Fixture.app(Fixture.alpha)
        let order = model.libraryApps.map(\.id)
        model.selection.click(alpha.id, command: false, shift: false, in: order)
        model.selection.click(Fixture.id(Fixture.beta), command: true, shift: false, in: order)
        model.hideChosen()
        await Fixture.turns { !source.moves.isEmpty }
        #expect(source.moves.first == IconPaneFixture.moves(IconPaneArrange.send([alpha], to: .hidden)))
    }

    @Test("Thaw's spacers, group folders and modules are left out")
    func notApps() {
        let thaw = { (title: String) in ItemsFixture.item(title, tag: MenuBarItemTag(namespace: .thaw, title: title, instanceIndex: 0)) }
        let spacer = thaw(MenuBarSpacerManager.autosavePrefix + "1")
        let folder = thaw(GroupFolders.autosavePrefix + "1")
        let module = ItemsFixture.item("Widgets", bundle: Constants.bundleIdentifier + ".module.widgets")
        let source = Fixture.Source(Fixture.content([.visible: [Fixture.alpha, spacer, folder, module], .hidden: []]))
        #expect(source.model().content.apps.map(\.name) == ["Alpha"])
    }

    @Test("The page shows the workshop only while its flag is on", .scratchDefaults)
    func editorChoice() {
        #expect(LayoutEditorChoice.current == .bars)
        Defaults.set(true, forKey: .enableLayoutWorkshop)
        #expect(LayoutEditorChoice.current == .workshop)
    }
}

private extension IconPaneCommand {
    @MainActor var moves: [LayoutBatchMove] {
        IconPaneFixture.moves(self)
    }
}
