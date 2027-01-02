//
//  AudioControl.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreAudio

/// The sound choices of the audio card's menu.
enum AudioControl {
    struct Output: Equatable {
        let id: AudioObjectID
        let name: String
        let isCurrent: Bool
    }

    struct Microphone: Equatable {
        let id: AudioObjectID
        let isMuted: Bool
    }

    static func sections() -> [CardMenuSection] {
        sections(outputs: outputs(), microphone: microphone(), playing: AppUse.names(of: AudioReader.playingProcesses()))
    }

    /// One output is nothing to choose from.
    static func sections(outputs: [Output], microphone: Microphone?, playing: [String] = []) -> [CardMenuSection] {
        var sections: [CardMenuSection] = []
        if !playing.isEmpty {
            sections.append(CardMenuSection(items: [CardMenuItem(line: "Playing: \(playing.joined(separator: ", "))")]))
        }
        if outputs.count > 1 {
            sections.append(CardMenuSection(title: "Play sound through", items: outputs.map {
                CardMenuItem(title: $0.name, isOn: $0.isCurrent, action: .useOutput($0.id))
            }))
        }
        if let microphone {
            let item = CardMenuItem(
                title: microphone.isMuted ? "Unmute Microphone" : "Mute Microphone",
                action: .setMuted(!microphone.isMuted, microphone: microphone.id)
            )
            sections.append(CardMenuSection(items: [item]))
        }
        return sections
    }

    static func use(output: AudioObjectID) -> Bool {
        AudioReader.set(kAudioHardwarePropertyDefaultOutputDevice, of: AudioObjectID(kAudioObjectSystemObject), to: output)
    }

    static func setMuted(_ isMuted: Bool, microphone: AudioObjectID) -> Bool {
        AudioReader.set(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput, of: microphone, to: UInt32(isMuted ? 1 : 0))
    }

    /// The devices System Settings offers too: those that play, aren't hidden and may be the default.
    private static func outputs() -> [Output] {
        let current = AudioReader.defaultDevice(kAudioHardwarePropertyDefaultOutputDevice)
        return (AudioReader.devices() ?? []).filter { device in
            AudioReader.value(kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioDevicePropertyScopeOutput, of: device.id, default: UInt32(0)) == 1
                && AudioReader.value(kAudioDevicePropertyIsHidden, of: device.id, default: UInt32(0)) != 1
        }
        .map { Output(id: $0.id, name: $0.name, isCurrent: $0.id == current) }
    }

    /// Nil without a microphone, or with one that has no mute the Mac can change.
    private static func microphone() -> Microphone? {
        guard let id = AudioReader.defaultDevice(kAudioHardwarePropertyDefaultInputDevice),
              AudioReader.isSettable(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput, of: id),
              let mute = AudioReader.value(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput, of: id, default: UInt32(0))
        else { return nil }
        return Microphone(id: id, isMuted: mute == 1)
    }
}
