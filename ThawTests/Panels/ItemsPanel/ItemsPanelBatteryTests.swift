//
//  ItemsPanelBatteryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import IOKit.ps
import SwiftUI
import Testing
@testable import Thaw

@MainActor
@Suite("The Your Items panel's battery line")
struct ItemsPanelBatteryTests {
    private func battery(_ level: Int, pluggedIn: Bool = false, charging: Bool = false, minutes: Int = -1) -> ItemsPanelBattery? {
        ItemsPanelBattery([
            kIOPSTypeKey: kIOPSInternalBatteryType,
            kIOPSCurrentCapacityKey: level,
            kIOPSMaxCapacityKey: 100,
            kIOPSPowerSourceStateKey: pluggedIn ? kIOPSACPowerValue : kIOPSBatteryPowerValue,
            kIOPSIsChargingKey: charging,
            charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey: minutes,
        ])
    }

    @Test("Says the time left or until full once the system knows it")
    func summary() throws {
        let time = Duration.seconds(190 * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        #expect(battery(62, minutes: 190)?.summary == "\(time) left")
        #expect(battery(62, pluggedIn: true, charging: true, minutes: 190)?.summary == "\(time) until full")
        #expect(battery(62)?.minutes == nil, "the system says -1 while it is working it out")
        #expect(battery(100, pluggedIn: true, minutes: 190)?.minutes == nil, "plugged in and full, nothing is running out")
        #expect(try #require(battery(62)).level == 0.62.formatted(.percent))
    }

    @Test("The symbol follows the level, and shows the bolt on power")
    func symbols() {
        #expect([100, 75, 50, 25, 5].map { battery($0)?.symbol } == [
            "battery.100percent", "battery.75percent", "battery.50percent", "battery.25percent", "battery.0percent",
        ])
        #expect(battery(5, pluggedIn: true)?.symbol == "battery.100percent.bolt")
    }

    @Test("A UPS, or a battery without a capacity, isn't the Mac's battery")
    func otherSources() {
        #expect(ItemsPanelBattery([kIOPSTypeKey: kIOPSUPSType, kIOPSCurrentCapacityKey: 50, kIOPSMaxCapacityKey: 100]) == nil)
        #expect(ItemsPanelBattery([kIOPSTypeKey: kIOPSInternalBatteryType, kIOPSCurrentCapacityKey: 50, kIOPSMaxCapacityKey: 0]) == nil)
    }

    @Test("The panel shows the line over the items")
    func line() async {
        let state = ItemsPanelState()
        state.battery = battery(62, minutes: 190)
        let source = ItemsPanelSource(
            menuBarItems: { [] }, groups: { [] }, icon: { _ in nil }, badge: { _ in nil }, run: { _ in }, openSettings: {}
        )
        let view = ItemsPanelView(source: source, state: state, press: { _ in }, openSettings: {})
        let texts = await OffscreenRender(AnyView(view), size: CGSize(width: 400, height: 300)).texts(once: "Open Settings…")
        #expect(texts.contains { $0.contains("left") })
    }
}
