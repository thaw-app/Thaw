//
//  SoundItemVolumeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// Stands in for the Mac's output, so no test changes the real volume.
@MainActor
private final class FakeOutput {
    var volume: Float
    var isMuted: Bool
    var canMute = true
    var hasVolume = true
    var takesWrites = true
    private(set) var writes = 0
    private(set) var shown: [String] = []

    init(volume: Float, isMuted: Bool = false) {
        self.volume = volume
        self.isMuted = isMuted
    }

    var control: SoundItemVolume {
        SoundItemVolume(output: { self.output }, showHUD: { self.shown.append("\($0) \(String(localized: $1))") })
    }

    private var output: SoundOutput? {
        guard hasVolume else { return nil }
        return SoundOutput(
            volume: volume,
            isMuted: isMuted,
            setVolume: { volume in self.write { self.volume = volume } },
            setMuted: canMute ? { isMuted in self.write { self.isMuted = isMuted } } : nil
        )
    }

    private func write(_ change: () -> Void) -> Bool {
        guard takesWrites else { return false }
        change()
        writes += 1
        return true
    }
}

@MainActor
@Suite("Volume from the Sound item")
struct SoundItemVolumeTests {
    @Test("A step is a sixteenth, and the ends hold", arguments: [
        (Float(0.5), 1, Float(0.5625)), (0.5, -2, 0.375), (0.98, 1, 1), (0.03, -1, 0), (1, 3, 1), (0, -3, 0),
    ])
    func steps(from: Float, steps: Int, expected: Float) {
        let output = FakeOutput(volume: from)
        output.control.change(by: steps)
        #expect(output.volume == expected)
        #expect(output.shown.count == 1, "the end of the range still answers")
    }

    @Test("Raising the volume unmutes, and lowering it stays muted")
    func muted() {
        let output = FakeOutput(volume: 0.5, isMuted: true)
        output.control.change(by: -1)
        #expect(output.isMuted)
        #expect(output.shown.last?.hasPrefix("speaker.slash.fill") == true)
        output.control.change(by: 1)
        #expect(!output.isMuted)
        #expect(output.volume == 0.5)
        #expect(output.shown.last?.hasPrefix("speaker.wave.3.fill") == true)
    }

    @Test("An output that can't be unmuted still shows as muted when raised")
    func fixedMute() {
        let output = FakeOutput(volume: 0.5, isMuted: true)
        output.canMute = false
        output.control.change(by: 1)
        #expect(output.volume == 0.5625)
        #expect(output.shown.last?.hasPrefix("speaker.slash.fill") == true)
    }

    @Test("A change the output doesn't take isn't shown as made")
    func refusedWrites() {
        let output = FakeOutput(volume: 0.5)
        output.control.change(by: -1)
        output.takesWrites = false
        output.control.change(by: 1)
        #expect(output.shown.first == output.shown.last)
        output.control.toggleMute()
        #expect(output.shown.last?.hasPrefix("speaker.wave.3.fill") == true)
    }

    @Test("A middle click mutes and unmutes without touching the volume")
    func toggleMute() {
        let output = FakeOutput(volume: 0.5)
        output.control.toggleMute()
        #expect(output.isMuted)
        output.control.toggleMute()
        #expect(!output.isMuted)
        #expect(output.volume == 0.5)
        #expect(output.shown.count == 2)
    }

    @Test("Outputs without a volume or a mute, and scrolls short of a step, do nothing")
    func nothingToChange() {
        let output = FakeOutput(volume: 0.5)
        output.control.change(by: 0)
        output.canMute = false
        output.control.toggleMute()
        output.hasVolume = false
        output.control.change(by: 1)
        output.control.toggleMute()
        #expect(output.writes == 0)
        #expect(output.shown.isEmpty)
    }

    @Test("The Mac's output is offered only when its volume can be set, and its mute only when it has one")
    func macOutput() {
        let device = AudioDevices.defaultDevice(input: false).flatMap { AudioDevices.canSetVolume($0) ? $0 : nil }
        let output = SoundOutput.systemDefault()
        #expect((output == nil) == (device == nil))
        #expect((output?.setMuted != nil) == (output != nil && device.map(AudioDevices.canMute) == true))
    }
}
