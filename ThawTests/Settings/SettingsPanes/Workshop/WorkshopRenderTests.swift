//
//  WorkshopRenderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

/// The workshop's views, drawn off screen over a source that moves nothing on the real bar.
@MainActor
@Suite("Workshop rendering", .serialized, .scratchDefaults)
struct WorkshopRenderTests {
    private typealias Fixture = WorkshopFixture

    private struct Host: View {
        let model: WorkshopModel
        @FocusState private var focus: WorkshopFocus?

        var body: some View {
            VStack {
                WorkshopStage(model: model, focus: $focus)
                WorkshopStripView(model: model, focus: $focus)
                WorkshopLibraryView(model: model, focus: $focus)
            }
            .coordinateSpace(.named(WorkshopSpace.name))
        }
    }

    private func render(_ model: WorkshopModel) -> OffscreenRender<AnyView> {
        OffscreenRender(settingsPage: Host(model: model), appState: AppState(), size: CGSize(width: 700, height: 900))
    }

    @Test("The stage and library draw every app, and the strip counts them, edits one chosen app or counts several")
    func draws() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let page = render(model)

        let texts = await page.texts(once: "3 apps visible")
        for name in ["Alpha", "Beta", "Clock", "Gamma", "Timer", "Menu Bar Items", "2 apps hidden", "Sort By", "Visible 3"] {
            #expect(texts.contains(name), "\(name) is drawn")
        }

        let order = model.libraryApps.map(\.id)
        model.selection.click(Fixture.id(Fixture.alpha), command: false, shift: false, in: order)
        await page.settle { !page.elements(role: .button, label: "Edit").isEmpty }
        #expect(!page.elements(role: .button, label: "Edit").isEmpty)

        model.selection.click(Fixture.id(Fixture.beta), command: true, shift: false, in: order)
        let several = await page.texts(once: "2 apps selected")
        #expect(several.contains("2 apps selected"))
        #expect(page.elements(role: .button, label: "Edit").isEmpty)
    }

    @Test("VoiceOver's Hide on an app in the library moves it to Hidden")
    func voiceOverHide() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let page = render(model)
        _ = await page.texts(once: "Alpha")
        let cell = try #require(page.elements().first { element in
            OffscreenAccessibility.label(of: element) == "Alpha"
                && (OffscreenAccessibility.object("accessibilityCustomActions", of: element) as? [NSAccessibilityCustomAction])?.isEmpty == false
        })
        let actions = try #require(OffscreenAccessibility.object("accessibilityCustomActions", of: cell) as? [NSAccessibilityCustomAction])
        #expect(actions.map(\.name) == ["Hide"])
        let hide = try #require(actions.first)
        if let handler = hide.handler {
            _ = handler()
        } else if let target = hide.target as? NSObject, let selector = hide.selector {
            _ = target.perform(selector, with: hide)
        }
        await Fixture.turns { !source.moves.isEmpty }
        #expect(try source.moves.first == IconPaneFixture.moves(IconPaneArrange.send([Fixture.app(Fixture.alpha)], to: .hidden)))
    }

    private func renderPocket(_ model: WorkshopModel, height: CGFloat = 900) -> OffscreenRender<AnyView> {
        OffscreenRender(settingsPage: LayoutWorkshop(model: model), appState: AppState(), size: CGSize(width: 700, height: height))
    }

    @Test("The Pocket draws each app once, the hidden ones in the tray under the bar, and a toolbar that moves the chosen ones")
    func pocket() async throws {
        let source = Fixture.Source()
        let model = source.model(style: .pocket)
        let page = renderPocket(model)
        let texts = await page.texts(once: "Gamma")
        #expect(!texts.contains("Menu Bar Items"))
        #expect(!texts.contains("Hidden Items"))
        for name in ["Alpha", "Timer", "Clock", "Beta", "Gamma"] {
            #expect(page.elements().count { OffscreenAccessibility.label(of: $0) == name } == 1, "\(name) is drawn once")
        }
        let alpha = try #require(page.elements().first { OffscreenAccessibility.label(of: $0) == "Alpha" })
        let actions = OffscreenAccessibility.object("accessibilityCustomActions", of: alpha) as? [NSAccessibilityCustomAction]
        #expect(actions?.map(\.name) == ["Hide"])
        let beta = try #require(page.elements().first { OffscreenAccessibility.label(of: $0) == "Beta" })
        let read = ["accessibilityValue", "accessibilityValueDescription"].map { OffscreenAccessibility.object($0, of: beta) }
        #expect(read.contains { MenuBarSectionName.hidden.localizedName == "\($0 ?? "")" }, "\(read)")

        model.selection.click(Fixture.id(Fixture.beta), command: false, shift: false, in: model.pocketOrder.map(\.id))
        await page.settle { !page.elements(role: .button, label: "Show").isEmpty }
        #expect(page.elements(role: .button, label: "Hide").isEmpty)
        #expect(!page.elements(role: .button, label: "Deselect All").isEmpty)
        try page.press("Show")
        await Fixture.turns { !source.moves.isEmpty }
        #expect(try source.moves.first == IconPaneFixture.moves(IconPaneArrange.send([Fixture.app(Fixture.beta)], to: .visible)))
    }

    @Test("The tray wraps many hidden apps under the bar, folds Always Hidden, and the stage grows to hold it")
    func tray() async throws {
        let widths: [CGFloat] = [22, 26, 30, 34, 38, 28]
        let hidden = [Fixture.beta, Fixture.gamma] + (0 ..< 16).map { ItemsFixture.item("App \($0)", width: widths[$0 % widths.count]) }
        let delta = ItemsFixture.item("Delta", width: 22)
        let source = Fixture.Source(Fixture.content([.visible: [Fixture.alpha, Fixture.timer, Fixture.clock], .hidden: hidden, .alwaysHidden: [delta]]))
        let model = source.model(style: .pocket)
        let page = renderPocket(model, height: 600)
        _ = await page.texts(once: "App 15")
        await page.settle { model.stageFrame.height == model.stageHeight }
        #expect(model.stageFrame.height == model.stageHeight)
        #expect(model.tray.zones.first?.rows.count == 2)
        #expect(page.elements().allSatisfy { OffscreenAccessibility.label(of: $0) != "Delta" })

        model.selection.click(Fixture.id(Fixture.beta), command: false, shift: false, in: model.pocketOrder.map(\.id))
        await page.settle { !page.elements(role: .button, label: "Show").isEmpty }
        Attachment.record(try page.png(), named: "pocket-tray.png")
    }

    @Test("VoiceOver reads a handle's two sides and moves one app across it with each adjustment")
    func voiceOverHandle() async throws {
        let source = Fixture.Source()
        let model = source.model()
        let page = render(model)
        _ = await page.texts(once: "Edge between Hidden and Visible")
        let handle = try #require(page.elements(role: .slider, label: "Edge between Hidden and Visible").first)
        let read = ["accessibilityValue", "accessibilityValueDescription"].map { OffscreenAccessibility.object($0, of: handle) }
        #expect(read.contains { "\($0 ?? "")" == "2 apps hidden and 3 apps visible" }, "\(read)")
        _ = handle.perform(NSSelectorFromString("accessibilityPerformIncrement"))
        await Fixture.turns { !source.undos.isEmpty }
        #expect(try source.moves.first == IconPaneFixture.moves(IconPaneArrange.drop(
            [Fixture.id(Fixture.alpha)], before: nil, in: .hidden, content: Fixture.content()
        )))
    }
}
