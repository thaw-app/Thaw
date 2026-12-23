//
//  SoundPanelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreAudio
import CoreGraphics
import Testing
@testable import ThawExtraHelper

@Suite("Sound panel")
struct SoundPanelTests {
    @Test("Each device shows its kind, and built-in speakers show the Mac", arguments: [
        (kAudioDeviceTransportTypeBuiltIn, "MacBook Pro Speakers", "laptopcomputer"),
        (kAudioDeviceTransportTypeBuiltIn, "Mac mini Speakers", "macmini"),
        (kAudioDeviceTransportTypeBuiltIn, "Speakers", "speaker.wave.2.fill"),
        (kAudioDeviceTransportTypeDisplayPort, "MAG 272U X24", "display"),
        (kAudioDeviceTransportTypeHDMI, "TV", "display"),
        (kAudioDeviceTransportTypeAirPlay, "Kitchen", "airplayaudio"),
        (kAudioDeviceTransportTypeVirtual, "Teams Audio", "waveform"),
        (kAudioDeviceTransportTypeUSB, "Interface", "hifispeaker.fill"),
    ])
    func deviceSymbols(transport: UInt32, name: String, symbol: String) {
        #expect(AudioDevices.deviceSymbolName(transport: transport, name: name, headphones: nil) == symbol)
    }

    @Test("Headphones keep their own symbol")
    func headphones() {
        #expect(AudioDevices.deviceSymbolName(transport: kAudioDeviceTransportTypeBluetooth, name: "AirPods", headphones: "airpods.pro") == "airpods.pro")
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
