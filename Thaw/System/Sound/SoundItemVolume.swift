//
//  SoundItemVolume.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawUI

/// An audio output whose volume macOS can set.
struct SoundOutput {
    let volume: Float
    let isMuted: Bool
    /// Whether the output took it, as one that was just unplugged doesn't.
    let setVolume: (Float) -> Bool
    /// Nil when the output has no mute.
    let setMuted: ((Bool) -> Bool)?
}

extension SoundOutput {
    /// The current default output, or nil when it has no volume to set, as with most monitors.
    static func systemDefault() -> SoundOutput? {
        guard let device = AudioDevices.defaultDevice(input: false),
              AudioDevices.canSetVolume(device),
              let volume = AudioDevices.volume(of: device)
        else { return nil }
        return SoundOutput(
            volume: volume,
            isMuted: AudioDevices.isMuted(device),
            setVolume: { AudioDevices.setVolume($0, of: device) },
            setMuted: AudioDevices.canMute(device) ? { AudioDevices.setMuted($0, of: device) } : nil
        )
    }
}

/// Changes the default output's volume from the Sound item, and shows the result under the menu bar.
struct SoundItemVolume {
    /// One press of a volume key.
    static let step: Float = 1 / 16

    var output: @MainActor () -> SoundOutput? = SoundOutput.systemDefault
    var showHUD: (String, LocalizedStringResource) -> Void = { ThawHUD.show(symbol: $0, text: $1) }

    /// Raising the volume unmutes; lowering it leaves a muted output muted.
    func change(by steps: Int) {
        guard steps != 0, let output = output() else { return }
        let volume = min(max(output.volume + Float(steps) * Self.step, 0), 1)
        let isUnmuted = output.isMuted && steps > 0 && output.setMuted?(false) == true
        let isSet = volume == output.volume || output.setVolume(volume)
        show(isSet ? volume : output.volume, isMuted: output.isMuted && !isUnmuted)
    }

    func toggleMute() {
        guard let output = output(), let setMuted = output.setMuted else { return }
        let isMuted = setMuted(!output.isMuted) ? !output.isMuted : output.isMuted
        show(output.volume, isMuted: isMuted)
    }

    private func show(_ volume: Float, isMuted: Bool) {
        let text: LocalizedStringResource = if isMuted {
            LocalizedStringResource("Muted", comment: "Shown under the menu bar after scrolling over or middle-clicking the Sound item mutes the sound.")
        } else {
            "\(volume.formatted(.percent.precision(.fractionLength(0))))"
        }
        showHUD(AudioDevices.symbolName(muted: isMuted, volume: volume), text)
    }
}
