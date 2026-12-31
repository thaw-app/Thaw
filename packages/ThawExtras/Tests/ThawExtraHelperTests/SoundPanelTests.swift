//
//  SoundPanelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreAudio
import CoreGraphics
import Foundation
import Testing
@testable import ThawExtraHelper

@Suite("Sound panel")
struct SoundPanelTests {
    @Test("Each device shows its kind, and built-in speakers show the Mac", arguments: [
        (kAudioDeviceTransportTypeBuiltIn, "MacBook Pro Speakers", "laptopcomputer"),
        (kAudioDeviceTransportTypeBuiltIn, "Mac mini Speakers", "macmini.fill"),
        (kAudioDeviceTransportTypeBuiltIn, "Speakers", "speaker.wave.2.fill"),
        (kAudioDeviceTransportTypeDisplayPort, "MAG 272U X24", "display"),
        (kAudioDeviceTransportTypeHDMI, "TV", "display"),
        (kAudioDeviceTransportTypeAirPlay, "Kitchen", "airplayaudio"),
        (kAudioDeviceTransportTypeVirtual, "Teams Audio", "waveform"),
        (kAudioDeviceTransportTypeUSB, "Interface", "speaker.wave.2.fill"),
    ])
    func deviceSymbols(transport: UInt32, name: String, symbol: String) {
        #expect(AudioDevices.deviceSymbolName(transport: transport, name: name, headphones: nil) == symbol)
    }

    @Test("Headphones keep their own symbol")
    func headphones() {
        #expect(AudioDevices.deviceSymbolName(transport: kAudioDeviceTransportTypeBluetooth, name: "AirPods", headphones: "airpods.pro") == "airpods.pro")
    }

    @Test("Devices are listed in Apple's order")
    func listOrder() {
        let transports = [
            kAudioDeviceTransportTypeBuiltIn, kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeUSB,
            kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeAirPlay,
        ]
        #expect(transports.map(AudioDevices.listOrder(transport:)) == [0, 1, 2, 3, 4])
    }

    @Test("The charge of both earbuds and the case is found by the output's address")
    func headphoneBattery() throws {
        let report = Data("""
        {"SPBluetoothDataType": [{"device_connected": [
            {"AirPods Pro": {"device_address": "AA:BB:CC:DD:EE:0F", "device_batteryLevelLeft": "78%", "device_batteryLevelRight": "76%", "device_batteryLevelCase": "85%"}},
            {"Headset": {"device_address": "AA:BB:CC:DD:EE:01", "device_batteryLevelMain": "40%"}},
            {"Keyboard": {"device_address": "AA:BB:CC:DD:EE:02"}}
        ]}]}
        """.utf8)
        let batteries = try #require(HeadphoneBattery.parse(report))
        let airPods = try #require(batteries[AudioDevices.bluetoothAddress(deviceUID: "AA-BB-CC-DD-EE-0f:output")])
        #expect(airPods.headphones == 77)
        #expect(airPods.chargingCase == 85)
        #expect(batteries["AA:BB:CC:DD:EE:01"]?.headphones == 40)
        #expect(batteries["AA:BB:CC:DD:EE:02"] == nil)
        #expect(HeadphoneBattery.parse(Data()) == nil)
    }

    @MainActor
    @Test("Battery readings never overlap, and a failed one keeps the last values")
    func batteryReadings() async {
        let model = SoundPanelModel()
        let charged = ["AA": HeadphoneBattery(main: 80)]
        var readings: [[String: HeadphoneBattery]?] = [["AA": HeadphoneBattery(main: 90)], charged]
        await model.updateBatteries {
            // Asked for during a reading: it must wait for this one instead of starting another.
            if readings.count == 2 {
                await model.updateBatteries { Issue.record("Two readings at once"); return nil }
            }
            return readings.removeFirst()
        }
        #expect(readings.isEmpty)
        #expect(model.batteries == charged)
        await model.updateBatteries { nil }
        #expect(model.batteries == charged)
    }

    @Test("Only AirPods that come with a charging case show one")
    func chargingCase() {
        #expect(AudioDevices.chargingCaseSymbolName(for: "airpods.pro") == "airpods.pro.chargingcase.wireless.fill")
        #expect(AudioDevices.chargingCaseSymbolName(for: "airpods.max") == nil)
        #expect(AudioDevices.chargingCaseSymbolName(for: "headphones") == nil)
    }

    @MainActor
    @Test("The panel hangs centred under its item, kept on the screen")
    func panelPlacement() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let size = CGSize(width: 300, height: 200)
        let middle = ControlCenterPanel.origin(for: size, below: CGRect(x: 490, y: 800, width: 20, height: 24), on: screen)
        #expect(middle == CGPoint(x: 350, y: 594))
        let edge = ControlCenterPanel.origin(for: size, below: CGRect(x: 970, y: 800, width: 20, height: 24), on: screen)
        #expect(edge.x == 694)
    }

    @Test("Panels take the menu bar's look, and are dark when macOS doesn't give one")
    func menuBarLook() {
        #expect(MenuBarLook.appearance(menuBarIsDark: false)?.name == .aqua)
        #expect(MenuBarLook.appearance(menuBarIsDark: true)?.name == .darkAqua)
        #expect(MenuBarLook.appearance(menuBarIsDark: nil)?.name == .darkAqua)
    }

    @MainActor
    @Test("The panel leaves its outline to the glass")
    func panelHasNoWindowShadow() {
        #expect(!ControlCenterPanel.makePanel().hasShadow)
    }
}

@Suite("Bluetooth panel")
struct BluetoothPanelTests {
    @MainActor
    @Test("A connected device says so, and an idle one has no second line")
    func deviceDetail() {
        let model = BluetoothPanelModel()
        let connected = BluetoothDeviceRow(address: "a", name: "AirPods", isConnected: true, symbolName: "headphones")
        let idle = BluetoothDeviceRow(address: "b", name: "Keyboard", isConnected: false, symbolName: "keyboard")
        #expect(model.detail(for: connected) == "Connected")
        #expect(model.detail(for: idle) == nil)
    }
}
