//
//  WorkshopFeedbackTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// What the desktop under the stage's bar says, and the bar scrolling under a drag held near an end.
@MainActor
@Suite("Workshop feedback")
struct WorkshopFeedbackTests {
    private typealias Fixture = WorkshopFixture

    @Test("Section names sit on either side of the boundary they share, and a narrow run pushes the next name left")
    func runLabels() {
        #expect(WorkshopRunLabels.minXs(runs: [(.hidden, 228 ... 272), (.visible, 272 ... 392)], widths: [40, 44]) == [226, 278])
        let narrow = WorkshopRunLabels.minXs(runs: [(.alwaysHidden, 100 ... 200), (.hidden, 200 ... 210), (.visible, 210 ... 392)], widths: [70, 44, 40])
        #expect(narrow == [86, 160, 216])
    }

    private func handle(_ content: IconPaneContent = Fixture.content(), reveal: WorkshopReveal = .hidden, to x: CGFloat) throws -> WorkshopHandle {
        var handle = try Fixture.handle(content, reveal: reveal)
        _ = handle.drag(to: x, at: .now)
        return handle
    }

    @Test("A dragged handle says what letting go does, counted, and nothing until it passes an app")
    func handleMessage() throws {
        let hide = try #require(WorkshopHandleMessage(handle(to: 330)))
        #expect(hide == .move(2, to: .hidden, from: .visible))
        #expect(hide.text == "Hide 2 apps")
        #expect(try WorkshopHandleMessage(handle(to: 250))?.text == "Show 1 app")
        #expect(try WorkshopHandleMessage(handle(to: 280)) == nil)

        // Clock first in Visible, from 312 to 362: past its middle the handle has passed only it.
        let locked = Fixture.content([.visible: [Fixture.clock, Fixture.alpha], .hidden: [Fixture.beta]])
        #expect(try WorkshopHandleMessage(handle(locked, to: 345))?.text == "1 app stays in place")
    }

    @Test("Always Hidden's handle says where its apps go either way")
    func alwaysHiddenMessage() throws {
        let content = Fixture.content([.visible: [Fixture.alpha], .hidden: [Fixture.gamma], .alwaysHidden: [Fixture.beta]])
        let bar = Fixture.bar(content, reveal: .alwaysHidden)
        let boundary = try #require(bar.boundaries.first)
        #expect(try WorkshopHandleMessage(handle(content, reveal: .alwaysHidden, to: boundary.x + 20))?.text == "Move 1 app to Always Hidden")
        #expect(try WorkshopHandleMessage(handle(content, reveal: .alwaysHidden, to: boundary.x - 15))?.text == "Move 1 app to Hidden")
    }

    @Test("Held near either end of a bar longer than the stage, the bar scrolls at a steady pace until it can't", arguments: [
        (CGPoint(x: 10, y: 10), 50.0, -WorkshopAutoscroll.speed),
        (CGPoint(x: -30, y: 10), 50, -WorkshopAutoscroll.speed),
        (CGPoint(x: 10, y: 10), 0, 0),
        (CGPoint(x: 395, y: 10), 50, WorkshopAutoscroll.speed),
        (CGPoint(x: 395, y: 10), 100, 0),
        (CGPoint(x: 200, y: 10), 50, 0),
        (CGPoint(x: 10, y: 80), 50, 0),
    ] as [(CGPoint, CGFloat, CGFloat)])
    func autoscroll(pointer: CGPoint, offset: CGFloat, velocity: CGFloat) {
        let stage = CGRect(x: 0, y: 0, width: Fixture.stageWidth, height: WorkshopStage.height)
        #expect(WorkshopAutoscroll.velocity(at: pointer, stage: stage, barHeight: 24, offset: offset, maxOffset: 100) == velocity)
        #expect(WorkshopAutoscroll.velocity(at: pointer, stage: stage, barHeight: 24, offset: offset, maxOffset: 0) == 0)
    }

    @Test("An app held still while the bar scrolls under it lands where the pointer is over the bar now")
    func scrolledUnderApp() async throws {
        let source = Fixture.Source()
        let model = source.model()
        model.drag(try Fixture.app(Fixture.beta), from: .library, to: CGPoint(x: 290, y: 10))
        model.barMinX = -40
        #expect(model.drag?.target == .bar(WorkshopBar.Slot(section: .visible, before: Fixture.id(Fixture.clock))))
        model.drop()
        await Fixture.turns { !source.undos.isEmpty }
    }

    @Test("A handle held still while the bar scrolls under it passes the apps that come under the pointer")
    func scrolledUnderHandle() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let boundary = try #require(model.bar.boundaries.first)
        model.dragHandle(boundary, by: 0, at: CGPoint(x: boundary.x, y: 10))
        #expect(model.dragPointer != nil)
        model.barMinX = -58
        #expect(model.handle?.crossing == [Fixture.alpha, Fixture.timer].map(Fixture.id))
        model.releaseHandle()
        #expect(model.dragPointer == nil)
        await Fixture.turns { !source.undos.isEmpty }
    }
}
