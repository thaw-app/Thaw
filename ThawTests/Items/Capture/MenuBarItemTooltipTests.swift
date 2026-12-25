//
//  MenuBarItemTooltipTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw
@testable import ThawAXProvider

/// The tooltip on the Thaw Bar and Layout tiles names each item, so an app's items can be told apart.
@MainActor
@Suite("An item's tooltip says which of its app's items it is", .serialized, .scratchDefaults)
struct MenuBarItemTooltipTests {
    private typealias Labels = MenuBarItemTooltip.Labels

    private func istat(_ identity: String, help: String? = nil, title: String? = nil) -> Labels {
        Labels(
            customName: nil,
            name: "iStat Menus",
            keepsName: false,
            help: help,
            title: title ?? "com.bjango.istatmenus.\(identity)",
            tagTitle: "com.bjango.istatmenus.\(identity)"
        )
    }

    @Test("iStat Menus' CPU, GPU and memory items read differently")
    func istatItemsAreDistinct() {
        let texts = ["cpu", "gpu", "memory"].map { MenuBarItemTooltip.text(for: istat($0)) }
        #expect(texts == ["iStat Menus: CPU", "iStat Menus: GPU", "iStat Menus: Memory"])
    }

    @Test("The app's own tooltip comes first, with the app name added only when it lacks one")
    func appTooltipWins() {
        #expect(MenuBarItemTooltip.text(for: istat("cpu", help: " CPU\n", title: "iStat Menus Sensors")) == "iStat Menus: CPU")
        #expect(MenuBarItemTooltip.text(for: istat("sensors", help: "iStat Menus Sensors")) == "iStat Menus Sensors")
    }

    @Test("Without a tooltip, a human title beats the identity and drops the repeated app name")
    func titleBeforeIdentity() {
        #expect(MenuBarItemTooltip.text(for: istat("weather", title: "iStat Menus Weather")) == "iStat Menus: Weather")
        #expect(MenuBarItemTooltip.text(for: istat("combined", title: "Combined Readout")) == "iStat Menus: Combined Readout")
    }

    @Test("The app's name is dropped from a title only as a whole word")
    func appNameInsideWordStays() {
        let title = { MenuBarItemTooltip.text(for: Labels(customName: nil, name: "Clock", keepsName: false, title: $0, tagTitle: "Item-0")) }
        #expect(title("Clockwork Pro") == "Clock: Clockwork Pro")
        #expect(title("Clock Pro") == "Clock: Pro")
        #expect(title("Clock: Pro") == "Clock: Pro")
    }

    @Test("An app's only item reads as the app, and its identity is added once the app has another")
    func onlyItemReadsAsApp() {
        let app = MenuBarItemTag.Namespace.string("com.example.tooltiponly")
        let items = ["statusItem", "syncItem"].enumerated().map { index, title in
            ItemsFixture.item(
                title, tag: MenuBarItemTag(namespace: app, title: title, instanceIndex: 0),
                x: 700, width: 22, windowID: CGWindowID(50 + index), ownerPID: 999_983, sourcePID: 999_983
            )
        }
        let alone = MenuBarItemTooltip.labels(for: items[0], customName: nil, among: [items[0]])
        #expect(MenuBarItemTooltip.text(for: alone) == alone.name)
        let paired = MenuBarItemTooltip.labels(for: items[0], customName: nil, among: items)
        #expect(MenuBarItemTooltip.text(for: paired) == "\(paired.name): statusItem")
        let unlisted = MenuBarItemTooltip.labels(for: items[0], customName: nil, among: [items[1]])
        #expect(!unlisted.isOnlyItem)
        #expect(MenuBarItemTooltip.onlyItemIDs(among: [items[0]]) == [items[0].uniqueIdentifier])
        #expect(MenuBarItemTooltip.onlyItemIDs(among: items).isEmpty)
        #expect(MenuBarItemTooltip.text(for: items[0], isOnlyItem: true) == alone.name)
    }

    @Test("An app's only item keeps a title written for people", arguments: ["combined", "Combined Readout"])
    func onlyItemKeepsHumanTitle(identity: String) {
        let labels = Labels(customName: nil, name: "Example", keepsName: false, isOnlyItem: true, title: "Combined Readout", tagTitle: identity)
        #expect(MenuBarItemTooltip.text(for: labels) == "Example: Combined Readout")
    }

    @Test("A custom name wins over the app's tooltip")
    func customNameWins() {
        var labels = istat("cpu", help: "CPU")
        labels.customName = "Processor"
        #expect(MenuBarItemTooltip.text(for: labels) == "Processor")
    }

    @Test("Opaque values leave the app name alone", arguments: [
        "Item-0", "_NS:12", "12345", "6F1C2A4B-1D2E-4F30-9A8B-7C6D5E4F3A2B",
    ])
    func opaqueFallsBackToAppName(value: String) {
        let labels = Labels(customName: nil, name: "Example", keepsName: false, help: value, title: value, tagTitle: value)
        #expect(MenuBarItemTooltip.text(for: labels) == "Example")
    }

    @Test("Apple's items keep their existing names, whatever their tooltip says")
    func appleItemsKeepNames() {
        let item = ItemsFixture.item(
            "WiFi", tag: MenuBarItemTag(namespace: .string("com.apple.controlcenter"), title: "WiFi", instanceIndex: 0),
            x: 700, width: 22, windowID: 41, ownerPID: 999_981, sourcePID: 999_981
        )
        let labels = MenuBarItemTooltip.labels(for: item, customName: nil)
        #expect(labels.keepsName)
        #expect(labels.help == nil)
        #expect(MenuBarItemTooltip.text(for: labels) == labels.name)
    }

    @Test("A concealed item keeps the tooltip its app set while it was on the bar")
    func concealedItemUsesRememberedHelp() {
        let namespace = MenuBarItemTag.Namespace.string("com.example.tooltipmonitor")
        let identity = "com.example.tooltipmonitor.gpu"
        let read = MenuBarItemAXProvider.RawItem(namespace: namespace, identityTitle: identity, displayTitle: identity, bounds: .zero, ownerPID: 1)
        _ = MenuBarItemHelpMemo.recording(["Graphics"], for: [read])
        // Read on the bar, then concealed: the item is built from a saved tag, with no title of its own.
        let item = ItemsFixture.item(
            identity, tag: MenuBarItemTag(namespace: namespace, title: identity, instanceIndex: 0),
            x: 700, width: 22, windowID: 42, ownerPID: 999_982, sourcePID: 999_982
        )
        let labels = MenuBarItemTooltip.labels(for: item, customName: nil)
        #expect(labels.help == "Graphics")
        #expect(MenuBarItemTooltip.text(for: labels) == "\(labels.name): Graphics")
    }

    @Test("Identities become words: bundle prefixes and separators go, known abbreviations are capitals")
    func humanizesIdentity() {
        #expect(MenuBarItemTooltip.humanized("com.bjango.istatmenus.status:cpu") == "CPU")
        #expect(MenuBarItemTooltip.humanized("battery_health") == "Battery Health")
        #expect(MenuBarItemTooltip.humanized("com.example.monitor.status:disk") == "Disk", "a short word is still a word")
        #expect(MenuBarItemTooltip.humanized("Item-3") == nil)
    }
}
