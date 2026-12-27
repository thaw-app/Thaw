//
//  DeviceBatteryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import notify
import Testing
@testable import Thwidgets

struct DeviceBatteryTests {
    private func source(_ name: String, _ category: String, _ percent: Int, _ more: [String: Any] = [:]) -> [String: Any] {
        ["Type": "Accessory Source", "Name": name, "Accessory Category": category, "Current Capacity": percent, "Max Capacity": 100, "Is Present": true]
            .merging(more) { $1 }
    }

    /// AirPods Pro in their case as macOS 27 reported them, with the identifiers made up.
    private var airPods: [[String: Any]] {
        func pods(_ part: String) -> [String: Any] {
            source("AirPods Pro", "Headset", 100, [
                "Accessory Identifier": "PODS", "Group Identifier": "GROUP", "Part Identifier": part, "Is Charged": true, "Is Charging": true,
                "Low Warn Level": 20, "Power Source State": "AC Power", "Transport Type": "Bluetooth LE", "Product ID": 8228, "Vendor ID": 76,
            ])
        }
        return [
            source("AirPods Pro Case", "Audio Battery Case", 93, [
                "Accessory Identifier": "CASE", "Group Identifier": "GROUP", "Part Identifier": "Case", "Is Charged": false, "Is Charging": false,
                "Low Warn Level": 25, "Power Source State": "Battery Power", "Transport Type": "Bluetooth LE", "Product ID": 8228, "Vendor ID": 76,
            ]),
            pods("Combined").merging(["Combined Parts": [pods("Left"), pods("Right")]]) { $1 },
        ]
    }

    @Test func `earbuds and their case are one device`() throws {
        let devices = DeviceBattery.devices(airPods)
        let parts: [DeviceBattery.Part] = [
            .init(place: .left, percent: 100, isCharging: true),
            .init(place: .right, percent: 100, isCharging: true),
            .init(place: .chargingCase, percent: 93, isCharging: false, lowPercent: 25),
        ]
        #expect(devices == [DeviceBattery(id: "GROUP", name: "AirPods Pro", kind: .headphones, parts: parts)])
        #expect(DeviceBattery.section(devices)?.items.map(\.title) == ["AirPods Pro: left 100%, right 100%, case 93%"])
        let content = CardContent(.devices(devices), after: nil)
        #expect(content.value == "93%" && content.detail == "AirPods Pro, case")
        #expect(content.graphic == .gauge(93))
        #expect(BarContent(.devices, content).graphic == .symbol("headphones"))
    }

    @Test func `earbuds with different charges come apart and are put together again`() {
        let devices = DeviceBattery.devices([
            source("AirPods", "Headset", 40, ["Group Identifier": "G", "Part Identifier": "Right"]),
            source("AirPods", "Headset", 15, ["Group Identifier": "G", "Part Identifier": "Left"]),
        ])
        #expect(DeviceBattery.section(devices)?.items.map(\.title) == ["AirPods: left 15%, right 40%"])
        #expect(CardContent(.devices(devices), after: nil).detail == "AirPods, left")
    }

    @Test func `a case alone keeps its name`() {
        let devices = DeviceBattery.devices([airPods[0]])
        #expect(DeviceBattery.section(devices)?.items.map(\.title) == ["AirPods Pro Case: 93%"])
        #expect(CardContent(.devices(devices), after: nil).detail == "AirPods Pro Case")
    }

    @Test func `the lowest battery that isn't charging is told first`() {
        let devices = DeviceBattery.devices([
            source("Magic Mouse", "Mouse", 8, ["Is Charging": true]), source("Keyboard", "Keyboard", 55), source("Trackpad", "Trackpad", 70),
        ])
        #expect(devices.map(\.name) == ["Keyboard", "Magic Mouse", "Trackpad"])
        let content = CardContent(.devices(devices), after: nil)
        #expect(content.value == "55%" && content.detail == "Keyboard")
        #expect(content.symbol == "keyboard.fill")
        #expect(!content.needsAttention)
        #expect(DeviceBattery.section(devices)?.items.map(\.title) == ["Keyboard: 55%", "Magic Mouse: 8% (charging)", "Trackpad: 70%"])
    }

    @Test func `only accessories that say how full they are count`() {
        #expect(DeviceBattery.devices([
            source("Mac", "", 50, ["Type": "InternalBattery"]), source("Gone", "Mouse", 50, ["Is Present": false]),
            source("Odd", "Mouse", 50, ["Max Capacity": 0]), ["Type": "Accessory Source", "Name": "Silent"], [:],
        ]).isEmpty)
        let nameless = DeviceBattery.devices([["Type": "Accessory Source", "Current Capacity": 300, "Max Capacity": 100]])
        #expect(DeviceBattery.section(nameless)?.items.map(\.title) == ["Device: 100%"])
        #expect(DeviceBattery.section([]) == nil)
        #expect(CardContent(.devices([]), after: nil).value == "No devices")
    }

    @Test(arguments: [(20, false, true), (21, false, false), (5, true, false)])
    func `a battery is low where macOS says so, unless it charges`(percent: Int, isCharging: Bool, isLow: Bool) {
        let devices = DeviceBattery.devices([source("Mouse", "Mouse", percent, ["Is Charging": isCharging])])
        #expect(CardContent(.devices(devices), after: nil).isNeeded(for: .usual) == isLow)
        #expect(DeviceBattery.devices([source("Case", "Audio Battery Case", 25, ["Low Warn Level": 25])]).first?.parts.first?.isLow == true)
    }

    @Test(arguments: [
        ("Headphone", DeviceBattery.Kind.headphones), ("Audio Battery Case", .headphones), ("Mouse", .mouse), ("Keyboard", .keyboard),
        ("Trackpad", .trackpad), ("Game Controller", .gameController), ("Speaker", .speaker), ("Stylus", .stylus), ("Toaster", .other),
    ])
    func `each kind has a symbol that exists`(category: String, kind: DeviceBattery.Kind) {
        #expect(DeviceBattery.Kind(category: category) == kind)
        #expect(NSImage(systemSymbolName: kind.symbol, accessibilityDescription: nil) != nil)
    }

    @Test func `this Mac's devices can be read`() {
        for part in DeviceBatteryReader.devices().flatMap(\.parts) {
            #expect((0 ... 100).contains(part.percent))
        }
        #expect(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "IOPSCopyPowerSourcesByType") != nil)
    }

    @Test func `an announcement reaches who listens`() async {
        let name = "org.thaw.cards.test.\(UUID().uuidString)"
        var signals = SystemAnnouncements.stream([name]).makeAsyncIterator()
        notify_post(name)
        #expect(await signals.next() != nil)
    }
}

@MainActor
struct DeviceCardTests {
    private let mouse = DeviceBattery(id: "M", name: "Mouse", kind: .mouse, parts: [.init(place: .whole, percent: 60, isCharging: false)])

    @Test func `the card comes and goes with the devices and is read only when something is announced`() async throws {
        let store = CardSettingsStore(file: URL.temporaryDirectory.appending(path: "ThwidgetsTests/\(UUID().uuidString)/Cards.json"))
        try store.place(.devices, .both)
        let reader = CountingReader(missing: [.devices])
        let engine = CardEngine(surface: .menuBar, store: store, reader: reader, firstReadingDelay: .zero)
        let host = FakeHost()
        let bar = MenuBarCards(engine: engine, store: store, host: host)
        bar.start()
        #expect(host.cards == [.devices] && host.visible.isEmpty)
        #expect(engine.models.isEmpty)
        try await wait { await reader.asked == [.devices] }

        await reader.connect([mouse])
        try await wait { host.visible == [.devices] }
        #expect(engine.models.map(\.card) == [.devices])
        #expect(host.drawings[.devices]?.last?.text == "60%")
        await reader.connect([])
        try await wait { host.visible.isEmpty && engine.models.isEmpty }
        let count = await reader.asked.count
        try await Task.sleep(for: .milliseconds(300))
        #expect(await reader.asked.count == count)
        bar.setAwake(false)
        await reader.connect([mouse])
        try await Task.sleep(for: .milliseconds(100))
        #expect(await reader.asked.count == count, "a hidden card doesn't listen")
    }
}
