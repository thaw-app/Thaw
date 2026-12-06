//
//  PunktoReorderTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import PunktoApp
import Testing

@MainActor
struct PunktoReorderTests {
    private func fakeWithApps(_ names: [String]) -> PunktoFake {
        let fake = PunktoFake()
        fake.apps = names.map { HideableApp(bundleID: "com.example.\($0)", name: $0.uppercased()) }
        return fake
    }

    @Test
    func `dropping an app on another reorders the visible list and sends the new order`() async {
        let fake = fakeWithApps(["a", "b", "c"])
        let model = fake.makeModel()
        await model.refreshPanel()

        model.drop(["com.example.c"], onto: model.visibleApps[0], hiding: false)
        #expect(model.visibleApps.map(\.bundleID) == ["com.example.c", "com.example.a", "com.example.b"])
        #expect(fake.orders.last?.visible == ["com.example.c", "com.example.a", "com.example.b"])
        #expect(fake.moved == ["com.example.c"])
    }

    @Test
    func `hidden apps the panel never placed are listed in menu bar order, not by name`() async {
        let fake = fakeWithApps(["c", "a", "b"])
        fake.saved = ["com.example.c", "com.example.a", "com.example.b"]
        fake.hiddenOrder = ["com.example.b"]
        let model = fake.makeModel()
        await model.refreshPanel()

        #expect(model.hiddenApps.map(\.bundleID) == ["com.example.b", "com.example.c", "com.example.a"])
    }

    @Test
    func `dropping a visible app on a hidden one hides it there, and the hidden order is kept`() async {
        let fake = fakeWithApps(["a", "b", "c"])
        fake.saved = ["com.example.a", "com.example.b"]
        fake.hiddenOrder = ["com.example.a", "com.example.b"]
        let model = fake.makeModel()
        await model.refreshPanel()
        #expect(model.hiddenApps.map(\.bundleID) == ["com.example.a", "com.example.b"])

        model.drop(["com.example.c"], onto: model.hiddenApps[1], hiding: true)
        #expect(model.hiddenApps.map(\.bundleID) == ["com.example.a", "com.example.c", "com.example.b"])
        #expect(fake.hiddenOrder == ["com.example.a", "com.example.c", "com.example.b"])
        #expect(fake.saved.contains("com.example.c"))
    }

    @Test
    func `a chosen app that isn't running keeps its place in the hidden order through any reorder`() async {
        let fake = fakeWithApps(["a", "c", "d", "e", "f"])
        fake.saved = ["com.example.a", "com.example.b", "com.example.c", "com.example.d"]
        fake.hiddenOrder = ["com.example.a", "com.example.b", "com.example.c", "com.example.d"]
        let model = fake.makeModel()
        await model.refreshPanel()
        let kept = ["com.example.d", "com.example.a", "com.example.b", "com.example.c"]

        model.drop(["com.example.d"], onto: model.hiddenApps[0], hiding: true)
        #expect(fake.orders.last?.hidden == kept)
        #expect(model.hiddenOrder == kept)

        model.nudge(model.visibleApps[0], by: 1)
        #expect(fake.orders.last?.hidden == kept)
    }

    @Test
    func `a drop of anything but the panel's own rows changes nothing`() async {
        let fake = fakeWithApps(["a", "b"])
        let model = fake.makeModel()
        await model.refreshPanel()

        model.dropAtEnd(["some dragged text"], hiding: true)
        model.drop(["com.example.gone", "com.example.b"], onto: model.visibleApps[0], hiding: true)
        #expect(fake.saved == ["com.example.b"])
        #expect(model.hiddenApps.map(\.bundleID) == ["com.example.b"])
    }

    @Test
    func `Move Up and Move Down step an app past its neighbour, and stop at the ends`() async {
        let fake = fakeWithApps(["a", "b", "c"])
        let model = fake.makeModel()
        await model.refreshPanel()
        let first = model.visibleApps[0]

        model.nudge(first, by: -1)
        #expect(fake.orders.isEmpty)
        model.nudge(first, by: 1)
        #expect(model.visibleApps.map(\.bundleID) == ["com.example.b", "com.example.a", "com.example.c"])
    }

    @Test
    func `one of Apple's items that macOS keeps on the bar can be ordered but never hidden`() async {
        let fake = fakeWithApps(["a", "b"])
        fake.apps.append(HideableApp(bundleID: "system:status:clock::Clock", name: "Clock", isLocked: true))
        fake.apps.append(HideableApp(bundleID: "system:status:wifi::WiFi", name: "Wi-Fi"))
        let model = fake.makeModel()
        await model.refreshPanel()

        model.setHidden(true, for: ["system:status:clock::Clock", "system:status:wifi::WiFi", "com.example.a"])
        #expect(fake.saved == ["com.example.a", "system:status:wifi::WiFi"])

        #expect(model.drop(["system:status:clock::Clock"], onto: model.visibleApps[0], hiding: false))
        #expect(model.visibleApps.first?.bundleID == "system:status:clock::Clock")
        #expect(model.hidden == ["com.example.a", "system:status:wifi::WiFi"])

        #expect(!model.dropAtEnd(["system:status:clock::Clock"], hiding: true))
        #expect(model.lockReason(for: "system:status:clock::Clock") == "macOS keeps this item shown, so it can’t be hidden.")
        #expect(model.lockReason(for: "com.example.b") == nil)
    }

    @Test
    func `under Native every one of Apple's items says why it can't be hidden`() async {
        let fake = fakeWithApps(["a"])
        fake.method = .native
        fake.apps.append(HideableApp(bundleID: "system:status:wifi::WiFi", name: "Wi-Fi"))
        let model = fake.makeModel()
        await model.refreshPanel()

        #expect(model.lockReason(for: "system:status:wifi::WiFi") == "Native hiding can’t hide macOS’s own items.")
        #expect(model.lockReason(for: "com.example.a") == nil)
    }

    @Test
    func `dropping on a list away from its rows puts the apps at its end, whichever list they came from`() async {
        let fake = fakeWithApps(["a", "b", "c"])
        let model = fake.makeModel()
        await model.refreshPanel()

        model.dropAtEnd(["com.example.a"], hiding: false)
        #expect(model.visibleApps.map(\.bundleID) == ["com.example.b", "com.example.c", "com.example.a"])
        #expect(!model.dropAtEnd(["com.example.a"], hiding: false))

        model.dropAtEnd(["com.example.b"], hiding: true)
        #expect(model.hiddenApps.map(\.bundleID) == ["com.example.b"])
        #expect(model.visibleApps.map(\.bundleID) == ["com.example.c", "com.example.a"])
    }
}
