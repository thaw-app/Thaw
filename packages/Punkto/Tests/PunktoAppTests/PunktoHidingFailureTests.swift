//
//  PunktoHidingFailureTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
@testable import PunktoApp
import Testing

/// Hides that don't reach the bar, reorders without the order file, the panel's signals and the
/// ⌘-drag watch.
@MainActor
struct PunktoHidingFailureTests {
    @Test
    func `a show that fails at quit is reported, and the next release tries it again`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        #expect(!model.hidingFailed)

        fake.hidingFails = true
        #expect(model.release())
        #expect(fake.hides.last == [])
        #expect(model.hidingFailed)

        fake.hidingFails = false
        #expect(model.release())
        #expect(fake.hides.last == [])
        #expect(!model.hidingFailed)
        #expect(!model.release())
    }

    @Test
    func `a hide that fails is done again in full by the next refresh`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        fake.hidingFails = true
        let model = fake.makeModel()
        #expect(model.hidingFailed)

        fake.hidingFails = false
        fake.calls = []
        model.refresh(.settings)
        #expect(fake.calls == ["remember", "hide [\"com.example.a\"]"])
        #expect(!model.hidingFailed)
    }

    @Test
    func `a settings refresh retries a failed hide even when the choice is unchanged`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        fake.lastHideFailed = true
        model.refresh(.settings)

        #expect(fake.hides == [["com.example.a"], ["com.example.a"]])
        #expect(!model.hidingFailed)
    }

    @Test
    func `a click after a failed hide tries again, and opens the panel while it still fails`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        fake.hidingFails = true
        model.toggleHiding()
        #expect(model.hidingFailed)

        #expect(model.clicked(secondary: false) == .openPanel)
        #expect(fake.hides.last == [])

        fake.hidingFails = false
        #expect(model.clicked(secondary: false) == .toggled)
        #expect(fake.hides.last == ["com.example.a"])
        #expect(!model.hidingFailed)
    }

    @Test
    func `the panel shows the menu bar process's failure, but not while hiding is unavailable`() {
        let fake = PunktoFake()
        let model = fake.makeModel()
        fake.lastHideFailed = true
        #expect(model.hidingFailed)

        fake.available = false
        model.refresh()
        #expect(!model.hidingFailed)
    }

    @Test
    func `the panel's choice is read from the saved settings, under Native without Apple's items`() {
        let wifi = "\(PunktoInventory.systemPrefix)com.apple.menuextra.wifi"
        let fake = PunktoFake()
        let model = fake.makeModel()

        fake.saved = ["com.example.a", wifi]
        model.choicesChanged()
        #expect(fake.hides.last == ["com.example.a", wifi])

        fake.appListAccess = true
        model.setHidingMethod(.native)
        #expect(fake.saved == ["com.example.a"])
        #expect(fake.hides.last == ["com.example.a"])
    }

    @Test
    func `a launch under Native lets go of Apple's items chosen under Full`() {
        let wifi = "\(PunktoInventory.systemPrefix)com.apple.menuextra.wifi"
        let fake = PunktoFake()
        fake.method = .native
        fake.appListAccess = true
        fake.saved = ["com.example.a", wifi]
        _ = fake.makeModel()

        #expect(fake.saved == ["com.example.a"])
        #expect(fake.hides.last == ["com.example.a"])
    }

    @Test
    func `without the order file a reorder is refused and the panel asks for the file`() async {
        let fake = PunktoFake()
        fake.apps = ["a", "b", "c"].map { HideableApp(bundleID: "com.example.\($0)", name: $0.uppercased()) }
        fake.orderFileReadable = false
        let model = fake.makeModel()
        await model.refreshPanel()

        #expect(!model.drop(["com.example.c"], onto: model.visibleApps[0], hiding: false))
        #expect(model.visibleApps.map(\.bundleID) == ["com.example.a", "com.example.b", "com.example.c"])
        #expect(fake.orders.isEmpty)
        #expect(model.reorderNeedsAccess)

        // Hiding still works, since it needs no order.
        #expect(model.dropAtEnd(["com.example.a"], hiding: true))
        #expect(fake.saved == ["com.example.a"])

        fake.orderFileReadable = true
        await model.refreshPanel()
        #expect(!model.reorderNeedsAccess)
    }

    @Test
    func `a command drag in the menu bar begins a drag, and the release or a missed one ends it`() {
        #expect(PunktoDragWatch.change(for: .leftMouseDragged, command: true, inMenuBar: true, isDragging: false) == .began)
        #expect(PunktoDragWatch.change(for: .leftMouseDragged, command: false, inMenuBar: true, isDragging: false) == nil)
        #expect(PunktoDragWatch.change(for: .leftMouseDragged, command: true, inMenuBar: false, isDragging: false) == nil)
        #expect(PunktoDragWatch.change(for: .leftMouseDragged, command: true, inMenuBar: true, isDragging: true) == nil)
        #expect(PunktoDragWatch.change(for: .leftMouseUp, command: false, inMenuBar: false, isDragging: true) == .ended)
        #expect(PunktoDragWatch.change(for: .leftMouseDown, command: false, inMenuBar: false, isDragging: true) == .ended)
        #expect(PunktoDragWatch.change(for: .leftMouseUp, command: true, inMenuBar: true, isDragging: false) == nil)
    }

    @Test
    func `the menu bar strip is the gap above the visible frame, and at least the bar's thickness`() {
        let screen = NSRect(x: 0, y: 0, width: 1512, height: 982)
        let shown = PunktoDragWatch.menuBar(screenFrame: screen, visibleFrame: NSRect(x: 0, y: 0, width: 1512, height: 945), thickness: 24)
        #expect(shown == NSRect(x: 0, y: 945, width: 1512, height: 37))
        let autohidden = PunktoDragWatch.menuBar(screenFrame: screen, visibleFrame: screen, thickness: 24)
        #expect(autohidden == NSRect(x: 0, y: 958, width: 1512, height: 24))
    }
}
