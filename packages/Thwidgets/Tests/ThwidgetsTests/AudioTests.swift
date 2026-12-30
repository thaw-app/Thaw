//
//  AudioTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thwidgets

struct AudioTests {
    private let speakers = AudioDevice(id: 1, name: "Speakers", connection: "Built-in", isVirtual: false, kilohertz: 48)
    private let headset = AudioDevice(id: 2, name: "Headset", connection: "USB", isVirtual: false, kilohertz: 44.1)
    private let teams = AudioDevice(id: 3, name: "Teams", connection: "Virtual", isVirtual: true, kilohertz: 48)

    @Test func `a device that goes and the output that takes over are reported`() {
        let before = AudioSnapshot(output: headset, input: headset, devices: [speakers, headset])
        let after = AudioSnapshot(output: speakers, devices: [speakers, teams])
        #expect(after.events(since: before) == ["Headset disconnected", "Sound plays through Speakers", "No microphone"])
        #expect(before.events(since: after) == ["Headset connected", "Sound plays through Headset", "Microphone is Headset"])
        #expect(before.events(since: before).isEmpty)
    }

    @Test func `a read that fails keeps the devices and reports nothing`() {
        var state = AudioWatcher.State()
        #expect(state.take(AudioSnapshot(output: speakers, devices: [speakers]), at: .now) == [speakers.id])
        #expect(state.take(nil, at: .now).isEmpty)
        #expect(state.snapshot?.output == speakers)
        #expect(state.isStale)
        #expect(state.recent.section == nil)

        #expect(state.take(AudioSnapshot(output: headset, devices: [speakers, headset]), at: .now) == [headset.id])
        #expect(!state.isStale)
        #expect(state.recent.section?.lines.count == 2)
    }

    @Test func `devices found after a first read that fails are listened to but not reported as connected`() {
        var state = AudioWatcher.State()
        #expect(state.take(nil, at: .now).isEmpty)
        #expect(state.take(AudioSnapshot(output: speakers, devices: [speakers]), at: .now) == [speakers.id])
        #expect(state.recent.section == nil)
    }

    @Test func `the menu lists what is used and what else is plugged in`() {
        let report = AudioSnapshot(output: speakers, isInputInUse: true, devices: [speakers, headset, teams]).report
        #expect(report == [
            CardSection(title: "Output", lines: ["Speakers", "    Built-in, 48 kHz"]),
            CardSection(title: "Microphone", lines: ["None"]),
            CardSection(title: "Other devices", lines: ["Headset: USB, \(headset.format)"]),
        ])
    }

    @Test(arguments: [
        (CardSample.audio(output: "Speakers", volume: 0.42, isMuted: false), "42%", "42%", "speaker.wave.2.fill"),
        (.audio(output: "Speakers", volume: 0.42, isMuted: true), "Muted", "Muted", "speaker.slash.fill"),
        (.audio(output: "MSI", volume: nil, isMuted: false), "Fixed volume", "Fixed", "speaker.wave.2.fill"),
        (.audio(output: nil, volume: nil, isMuted: false), "No output", "–", "speaker.wave.2.fill"),
    ])
    func `the card says how loud it is`(sample: CardSample, value: String, short: String, symbol: String) {
        let content = CardContent(sample, after: nil)
        #expect(content.value == value)
        #expect(content.shortValue == short)
        #expect(BarContent(.audio, content).graphic == .symbol(symbol))
    }

    @MainActor
    @Test func `the menu shows each section under its title`() {
        let menu = NSMenu()
        CardMenu.fill(menu, description: "Audio: 42%", sections: [CardSection(title: "Output", lines: ["Speakers"]), CardSection(title: "Empty", lines: [])])
        #expect(menu.items.map(\.title) == ["Audio: 42%", "", "Output", "Speakers"])
    }
}
