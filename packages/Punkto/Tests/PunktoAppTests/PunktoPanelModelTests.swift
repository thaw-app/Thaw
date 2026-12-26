//
//  PunktoPanelModelTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
@testable import PunktoApp
import Testing

/// What the panel shows and changes: the lists, drops, selection, methods and settings.
@MainActor
struct PunktoPanelModelTests {
    @Test
    func `apps chosen in the panel are hidden at once, even while the others are shown`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        model.toggleHiding()

        fake.saved = ["com.example.a", "com.example.b"]
        model.choicesChanged()
        #expect(!model.isShowingHidden)
        #expect(fake.hides.last == ["com.example.a", "com.example.b"])
    }

    @Test
    func `the panel lists unchosen apps as visible, and chosen apps on the bar as hidden`() async {
        let fake = PunktoFake()
        fake.saved = ["com.example.b", "com.example.closed", "com.example.unknown"]
        let model = fake.makeModel()
        await model.refreshPanel()

        #expect(model.visibleApps == [.exampleA])
        #expect(model.hiddenApps == [HideableApp(bundleID: "com.example.b", name: "B")])
        #expect(model.hidden.contains("com.example.closed"))
    }

    @Test
    func `a drop hides or shows every dragged app at once, and a drop in the same list changes nothing`() {
        let fake = PunktoFake()
        let model = fake.makeModel()
        fake.calls = []

        model.setHidden(true, for: ["com.example.a", "com.example.b"])
        #expect(fake.saved == ["com.example.a", "com.example.b"])
        #expect(fake.calls == ["remember", "hide [\"com.example.a\", \"com.example.b\"]"])

        fake.calls = []
        model.setHidden(true, for: ["com.example.a"])
        #expect(fake.calls.isEmpty)

        model.setHidden(false, for: ["com.example.a", "com.example.b"])
        #expect(fake.saved.isEmpty)
        #expect(fake.calls == ["hide []", "restore"])
    }

    @Test
    func `clicks select like Thaw's Layout, and a drag carries the selection or the app alone`() async {
        let fake = PunktoFake()
        fake.apps.append(HideableApp(bundleID: "com.example.c", name: "C"))
        let model = fake.makeModel()
        await model.refreshPanel()
        let appB = HideableApp(bundleID: "com.example.b", name: "B")
        let appC = HideableApp(bundleID: "com.example.c", name: "C")

        model.select(.exampleA, kind: .replace)
        model.select(appC, kind: .extend)
        #expect(model.appsMoving(with: appB) == ["com.example.a", "com.example.b", "com.example.c"])

        model.select(appB, kind: .toggle)
        #expect(model.appsMoving(with: appB) == ["com.example.b"])
        #expect(model.appsMoving(with: appC) == ["com.example.a", "com.example.c"])
    }

    @Test
    func `moving apps clears the selection, and so does clearing it`() async {
        let fake = PunktoFake()
        let model = fake.makeModel()
        await model.refreshPanel()

        model.select(.exampleA, kind: .replace)
        model.setHidden(true, for: model.appsMoving(with: .exampleA))
        #expect(model.selection.isEmpty)
        #expect(fake.saved == ["com.example.a"])

        model.select(.exampleA, kind: .replace)
        #expect(model.selection.itemIDs == [.hidden: ["com.example.a"]])
        model.clearSelection()
        #expect(model.selection.isEmpty)
    }

    @Test
    func `Native without Control Center's app list hides nothing until the user grants it`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        #expect(fake.hides == [["com.example.a"]])

        model.setHidingMethod(.native)
        #expect(model.status == .needsAppListAccess)
        #expect(model.hidingMethod == .native)
        #expect(fake.hides == [["com.example.a"], []])
        #expect(fake.calls.contains("restore"))

        model.grantAppListAccess()
        #expect(model.status == .ready)
        #expect(fake.hides.last == ["com.example.a"])
    }

    @Test
    func `Control Center's list narrows the list but doesn't count as the layout table, which reordering needs`() async {
        let fake = PunktoFake()
        fake.narrowed = true
        fake.orderFileReadable = false
        let model = fake.makeModel()
        await model.refreshPanel()
        #expect(model.listIsNarrowed)
        #expect(!model.hasLayoutTable)

        fake.orderFileReadable = true
        await model.refreshPanel()
        #expect(model.hasLayoutTable)
    }

    @Test
    func `switching back to Full hides with Full again`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        fake.appListAccess = true
        let model = fake.makeModel()

        model.setHidingMethod(.native)
        model.setHidingMethod(.full)
        #expect(fake.method == .full)
        #expect(model.status == .ready)
        #expect(fake.hides.last == ["com.example.a"])
    }

    @Test
    func `the app list is read when the panel opens, not before`() async {
        let fake = PunktoFake()
        let model = fake.makeModel()
        model.toggleHiding()
        #expect(fake.appListReads == 0)

        await model.refreshPanel()
        #expect(fake.appListReads == 1)
        #expect(model.apps == fake.apps)
    }

    @Test
    func `asking for the order file narrows the list and reads the apps again`() async {
        let fake = PunktoFake()
        let model = fake.makeModel()
        #expect(!model.listIsNarrowed)

        fake.apps = [.exampleA]
        await model.narrowList()
        #expect(fake.narrowRequests == 1)
        #expect(model.listIsNarrowed)
        #expect(model.apps == [.exampleA])
    }

    @Test
    func `launch at login follows what the system reports`() {
        let fake = PunktoFake()
        let model = fake.makeModel()
        model.setLaunchesAtLogin(true)
        #expect(model.launchesAtLogin)
        model.setLaunchesAtLogin(false)
        #expect(!model.launchesAtLogin)
    }

    @Test
    func `the update switch shows the saved setting, as the panel opens and after a change`() async {
        let fake = PunktoFake()
        fake.checksForUpdates = true
        let model = fake.makeModel()
        await model.refreshPanel()
        #expect(model.checksForUpdates)
        model.setChecksForUpdates(false)
        #expect(!fake.checksForUpdates)
        #expect(!model.checksForUpdates)
    }

    @Test
    func `the arrow keys walk down Visible then Hidden, and Shift extends within a list`() async {
        let fake = PunktoFake()
        fake.apps.append(HideableApp(bundleID: "com.example.c", name: "C"))
        fake.saved = ["com.example.c"]
        let model = fake.makeModel()
        await model.refreshPanel()

        model.moveFocus(by: 1, extending: false)
        #expect(model.focusedApp == "com.example.a")
        model.moveFocus(by: 1, extending: true)
        #expect(model.selection.itemIDs == [.visible: ["com.example.a", "com.example.b"]])

        model.moveFocus(by: 1, extending: false)
        #expect(model.focusedApp == "com.example.c")
        #expect(model.selection.itemIDs == [.hidden: ["com.example.c"]])
        model.moveFocus(by: 1, extending: false)
        #expect(model.focusedApp == "com.example.c")
    }

    @Test
    func `the arrow keys skip a folded card, and folding a card drops its apps from the selection`() async {
        let fake = PunktoFake()
        fake.apps.append(HideableApp(bundleID: "com.example.c", name: "C"))
        fake.saved = ["com.example.c"]
        let model = fake.makeModel()
        await model.refreshPanel()

        model.moveFocus(by: -1, extending: false, skipping: [.hidden])
        #expect(model.focusedApp == "com.example.b")
        #expect(model.iconRowStep(down: true, grid: .underIcon, skipping: [.hidden]) == 0)

        model.cardFolded(.hidden)
        #expect(model.hasKeyboardTarget)
        model.cardFolded(.visible)
        #expect(!model.hasKeyboardTarget)
        model.moveFocus(by: 1, extending: false, skipping: [.visible])
        #expect(model.focusedApp == "com.example.c")
    }

    @Test
    func `Return moves what's selected to the other list, both ways at once`() async {
        let fake = PunktoFake()
        fake.saved = ["com.example.b"]
        let model = fake.makeModel()
        await model.refreshPanel()

        model.select(.exampleA, kind: .replace)
        model.select(HideableApp(bundleID: "com.example.b", name: "B"), kind: .toggle)
        model.moveSelectionToOtherList()
        #expect(fake.saved == ["com.example.a"])
        #expect(model.selection.isEmpty)
    }

    @Test
    func `without a selection Return moves the focused app, and a click hides the focus`() async {
        let fake = PunktoFake()
        let model = fake.makeModel()
        await model.refreshPanel()
        #expect(!model.hasKeyboardTarget)

        model.moveFocus(by: -1, extending: false)
        #expect(model.focusedApp == "com.example.b")
        model.clearSelection()
        #expect(!model.hasKeyboardTarget)

        model.moveFocus(by: 1, extending: false)
        model.select(.exampleA, kind: .replace)
        #expect(model.focusedApp == nil)
        model.moveSelectionToOtherList()
        #expect(fake.saved == ["com.example.a"])
    }

    @Test
    func `the menu bar icon style is saved and read back`() {
        let fake = PunktoFake()
        let model = fake.makeModel()
        #expect(model.iconStyle == .dot)

        model.setIconStyle(.none)
        #expect(fake.iconStyle == .none)
        #expect(model.iconStyle == .none)
    }

    @Test
    func `choosing the image style asks for a picture first and keeps the old style when none is picked`() {
        let fake = PunktoFake()
        fake.picksAnImage = false
        let model = fake.makeModel()

        model.setIconStyle(.custom)
        #expect(fake.iconChoices == 1)
        #expect(model.iconStyle == .dot)

        fake.picksAnImage = true
        model.setIconStyle(.custom)
        #expect(model.iconStyle == .custom)

        model.setIconStyle(.dot)
        model.setIconStyle(.custom)
        #expect(fake.iconChoices == 2)
        #expect(model.iconStyle == .custom)
    }

    @Test
    func `the panel notices missing Accessibility and asks for it`() async {
        let fake = PunktoFake()
        fake.accessibility = false
        let model = fake.makeModel()
        await model.refreshPanel()
        #expect(!model.hasAccessibility)

        fake.accessibility = true
        model.grantAccessibility()
        await model.refreshPanel()
        #expect(fake.accessibilityRequests == 1)
        #expect(model.hasAccessibility)
    }
}

extension PunktoPanelModelTests {
    @Test
    func `folding a card keeps what's selected in the other list`() async {
        let fake = PunktoFake()
        fake.saved = ["com.example.b"]
        let model = fake.makeModel()
        await model.refreshPanel()
        model.select(.exampleA, kind: .replace)
        model.select(HideableApp(bundleID: "com.example.b", name: "B"), kind: .toggle)

        model.cardFolded(.hidden)
        #expect(model.selection.itemIDs == [.visible: ["com.example.a"]])
    }

    @Test
    func `an app moved into a folded card is no longer the keyboard's`() async {
        let fake = PunktoFake()
        let model = fake.makeModel()
        await model.refreshPanel()
        model.moveFocus(by: 1, extending: false, skipping: [.hidden])
        model.moveSelectionToOtherList()
        #expect(model.focusedApp == "com.example.a")

        model.cardFolded(.hidden)
        #expect(!model.hasKeyboardTarget)
    }
}
