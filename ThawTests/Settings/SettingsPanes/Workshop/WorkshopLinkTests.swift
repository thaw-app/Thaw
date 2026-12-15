//
//  WorkshopLinkTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// The stage and the library as two views of the same apps: what the pointer lights, and how far a selection opens
/// the stage.
@MainActor
@Suite("Workshop link")
struct WorkshopLinkTests {
    private typealias Fixture = WorkshopFixture

    private let alpha = Fixture.id(Fixture.alpha)
    private let beta = Fixture.id(Fixture.beta)

    private func click(_ id: String, in model: WorkshopModel, command: Bool = false) {
        model.selection.click(id, command: command, shift: false, in: model.libraryApps.map(\.id))
    }

    @Test("Pointing at an app lights it in the other view only, and leaving an app keeps the one entered next")
    func pointer() {
        let pointer = WorkshopPointer(app: alpha, place: .library)
        #expect(pointer.lights(alpha, in: .stage))
        #expect(!pointer.lights(alpha, in: .library))
        #expect(!pointer.lights(beta, in: .stage))
        #expect(pointer.leaving(beta, in: .library) == pointer)
        #expect(pointer.leaving(alpha, in: .stage) == pointer)
        #expect(pointer.leaving(alpha, in: .library) == nil)
    }

    @Test("A selection opens the stage as far as its apps need, and gives it back when it clears")
    func loan() {
        var reveal = WorkshopStageReveal()
        reveal.choose(.collapsed)
        reveal.follow([.hidden])
        #expect(reveal.shown == .hidden)
        reveal.follow([.alwaysHidden, .visible])
        #expect(reveal.shown == .alwaysHidden)
        reveal.follow([.visible])
        #expect(reveal.shown == .alwaysHidden)
        reveal.follow([])
        #expect(reveal.shown == .collapsed)
    }

    @Test("What the person chose is never undone by the selection, and ends a loan")
    func chosen() {
        var reveal = WorkshopStageReveal()
        reveal.choose(.hidden)
        reveal.follow([.alwaysHidden])
        #expect(reveal.shown == .alwaysHidden)
        reveal.follow([])
        #expect(reveal.shown == .hidden)

        reveal.follow([.alwaysHidden])
        reveal.choose(.collapsed)
        #expect(reveal.shown == .collapsed)
        reveal.follow([])
        #expect(reveal.shown == .collapsed)
    }

    @Test("Choosing a hidden app opens a folded stage; clearing the choice folds it again")
    func selectionReveals() {
        let model = Fixture.Source().model()
        model.clickIcon(modifierFlags: [])
        click(beta, in: model)
        #expect(model.bar.sections == [.hidden, .visible])
        click(alpha, in: model, command: true)
        #expect(model.bar.sections == [.hidden, .visible])
        model.selection.clear()
        #expect(model.bar.sections == [.visible])
    }

    @Test("Folding with Thaw's icon while a hidden app is chosen stays folded as the bar is read again")
    func foldStays() {
        let source = Fixture.Source()
        let model = source.model()
        click(beta, in: model)
        model.clickIcon(modifierFlags: [])
        #expect(model.bar.sections == [.visible])
        model.show(source.content)
        #expect(model.bar.sections == [.visible])
    }

    @Test("Hiding a chosen app opens a folded stage where it went")
    func followsMove() async throws {
        let source = Fixture.Source()
        let model = source.model()
        model.clickIcon(modifierFlags: [])
        click(alpha, in: model)
        model.send([try Fixture.app(Fixture.alpha)], to: .hidden)
        #expect(model.bar.sections == [.hidden, .visible])
        await Fixture.turns { !source.undos.isEmpty }
    }

    @Test("Nothing lights while an app is carried")
    func notWhileDragging() throws {
        let model = Fixture.Source().model()
        model.pointerEntered(alpha, in: .library)
        #expect(model.isLit(alpha, in: .stage))
        model.drag(try Fixture.app(Fixture.alpha), from: .library, to: CGPoint(x: 290, y: 80))
        #expect(!model.isLit(alpha, in: .stage))
    }

    @Test("A chosen app out of view scrolls in with room beside it; one in view, or as far in as it goes, stays put", arguments: [
        (0.0, "Beta", nil),
        (104, "Beta", Optional(0.0)),
        (50, "Gamma", 20),
        (0, "Clock", 104),
        (104, "Clock", nil),
    ] as [(CGFloat, String, CGFloat?)])
    func bringIntoView(offset: CGFloat, name: String, expected: CGFloat?) {
        // 100 pt of stage over a 204 pt bar: Beta from 32, Gamma from 52, Clock ending at 196.
        let bar = Fixture.bar(stageWidth: 100)
        #expect(bar.offset(bringing: Fixture.id(ItemsFixture.item(name)), intoViewFrom: offset) == expected)
    }

    @Test("The bar keeps its trailing end as it grows, so the offset after a reveal is counted from there")
    func fromTrailing() {
        let bar = Fixture.bar(stageWidth: 100)
        #expect(bar.offset(fromTrailing: 0) == 104)
        #expect(bar.offset(fromTrailing: 30) == 74)
        #expect(bar.offset(fromTrailing: 500) == 0)
    }
}
