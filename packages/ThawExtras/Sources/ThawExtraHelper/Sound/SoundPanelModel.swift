//
//  SoundPanelModel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreAudio
import Observation

/// What the Sound panel shows and changes: the output's volume and mute, and the devices to
/// pick from. An HDMI or DisplayPort output whose volume macOS can't set is driven through the
/// monitor itself, over DDC.
@MainActor
@Observable
final class SoundPanelModel {
    struct Device: Identifiable, Equatable {
        let id: AudioObjectID
        let name: String
        let symbolName: String
        /// Set for Bluetooth headphones only.
        let bluetoothAddress: String?
    }

    private(set) var outputs: [Device] = []
    private(set) var inputs: [Device] = []
    private(set) var currentOutput: AudioObjectID?
    private(set) var currentInput: AudioObjectID?
    /// Nil when neither macOS nor the monitor can set the output's volume.
    private(set) var volume: Float?
    private(set) var isMuted = false
    private(set) var batteries: [String: HeadphoneBattery] = [:]
    /// Apple's panel lists inputs only when opened with Option held.
    var showsInputs = false

    /// Called when the volume or mute changes, for the menu bar icon.
    @ObservationIgnored var onLevelChange: (() -> Void)?

    /// True while the slider is held, so readings of older levels don't pull it back.
    @ObservationIgnored var isAdjusting = false {
        didSet { refreshLevel() }
    }

    @ObservationIgnored private var monitor: MonitorSpeakers?
    @ObservationIgnored private var pendingWrite: (level: Float, output: AudioObjectID)?
    @ObservationIgnored private var isWriting = false
    @ObservationIgnored private var isReadingBatteries = false
    @ObservationIgnored private var needsBatteryReading = false

    func refresh() {
        let devices = AudioDevices.all()
        outputs = Self.list(devices.filter(\.hasOutput))
        inputs = Self.list(devices.filter(\.hasInput))
        currentInput = AudioDevices.defaultDevice(input: true)
        let output = AudioDevices.defaultDevice(input: false)
        let outputChanged = output != currentOutput
        currentOutput = output
        guard let output else {
            monitor = nil
            setLevel(nil, muted: false)
            return
        }
        if let volume = AudioDevices.volume(of: output) {
            monitor = nil
            setLevel(volume, muted: AudioDevices.isMuted(output))
        } else if AudioDevices.isDisplayAudio(output) {
            if outputChanged || monitor == nil {
                connectMonitor(playing: output)
            }
        } else {
            monitor = nil
            setLevel(nil, muted: false)
        }
    }

    /// Reads only the output's volume and mute, since macOS reports each step of a change.
    func refreshLevel() {
        guard !isAdjusting, !isWriting, monitor == nil, let output = currentOutput,
              let volume = AudioDevices.volume(of: output)
        else { return }
        setLevel(volume, muted: AudioDevices.isMuted(output))
    }

    func setVolume(_ level: Float) {
        let level = min(max(level, 0), 1)
        // Dragging the slider up unmutes, as Apple's does.
        let unmutes = isMuted && level > 0
        if let monitor {
            if unmutes { monitor.setMuted(false) }
            monitor.setLevel(level)
        } else if let output = currentOutput {
            if unmutes { AudioDevices.setMuted(false, of: output) }
            write(level, to: output)
        }
        setLevel(level, muted: isMuted && !unmutes)
    }

    func toggleMute() {
        let muted = !isMuted
        if let monitor {
            monitor.setMuted(muted)
        } else if let output = currentOutput, AudioDevices.canMute(output) {
            AudioDevices.setMuted(muted, of: output)
        } else {
            return
        }
        setLevel(volume, muted: muted)
    }

    func selectOutput(_ id: AudioObjectID) {
        AudioDevices.setDefaultDevice(id, input: false)
    }

    func selectInput(_ id: AudioObjectID) {
        AudioDevices.setDefaultDevice(id, input: true)
    }

    /// The output, when it is a pair of AirPods with settings of its own.
    var airPods: Device? {
        outputs.first { $0.id == currentOutput && $0.symbolName.hasPrefix("airpods") }
    }

    /// The symbol of the output when it is Bluetooth headphones.
    var currentHeadphones: String? {
        outputs.first { $0.id == currentOutput && $0.bluetoothAddress != nil }?.symbolName
    }

    func battery(of device: Device) -> HeadphoneBattery? {
        device.bluetoothAddress.flatMap { batteries[$0] }
    }

    func refreshBatteries() async {
        guard (outputs + inputs).contains(where: { $0.bluetoothAddress != nil }) else { return }
        await updateBatteries(from: HeadphoneBattery.connected)
    }

    /// One reading at a time. A request made meanwhile reads again afterwards, since a device may have
    /// connected, and a failed reading keeps the last values.
    func updateBatteries(from read: () async -> [String: HeadphoneBattery]?) async {
        needsBatteryReading = true
        guard !isReadingBatteries else { return }
        isReadingBatteries = true
        while needsBatteryReading {
            needsBatteryReading = false
            if let reading = await read() { batteries = reading }
        }
        isReadingBatteries = false
    }

    func openAirPodsSettings() {
        SystemSettings.open("com.apple.HeadphoneSettings")
    }

    func openSettings() {
        SystemSettings.open("com.apple.Sound-Settings.extension")
    }

    /// Bluetooth takes over 10 ms to accept a level, so the write leaves the main thread and
    /// only the latest level is sent.
    private func write(_ level: Float, to output: AudioObjectID) {
        pendingWrite = (level, output)
        guard !isWriting else { return }
        isWriting = true
        Task {
            while let write = pendingWrite {
                pendingWrite = nil
                await Task.detached { AudioDevices.setVolume(write.level, of: write.output) }.value
            }
            isWriting = false
            refreshLevel()
        }
    }

    private func setLevel(_ volume: Float?, muted: Bool) {
        guard volume != self.volume || muted != isMuted else { return }
        self.volume = volume
        isMuted = muted
        onLevelChange?()
    }

    /// Reads the monitor's own level first, so the slider starts where its speakers are.
    private func connectMonitor(playing output: AudioObjectID) {
        let name = outputs.first { $0.id == output }?.name
        let monitors = ExternalMonitors.connected()
        let playing = MonitorAudio.monitors(playing: name, isDisplayAudio: true, among: monitors.map(\.name)).map { monitors[$0] }
        guard !playing.isEmpty else {
            monitor = nil
            setLevel(nil, muted: false)
            return
        }
        let speakers = MonitorSpeakers(monitors: playing)
        monitor = speakers
        Task { [weak self] in
            guard let reading = await speakers.read(), self?.monitor === speakers else { return }
            self?.setLevel(reading.level, muted: reading.muted)
        }
    }

    private static func list(_ devices: [AudioDevice]) -> [Device] {
        devices
            .map { (order: AudioDevices.listOrder(of: $0.id), device: $0) }
            .sorted { ($0.order, $0.device.name) < ($1.order, $1.device.name) }
            .map { entry in
                Device(
                    id: entry.device.id,
                    name: entry.device.name,
                    symbolName: AudioDevices.deviceSymbolName(of: entry.device.id),
                    bluetoothAddress: AudioDevices.bluetoothAddress(of: entry.device.id)
                )
            }
    }
}

/// The speakers of the monitors an output plays on. Writes are coalesced: a slider drag sends
/// only the latest level once the line is free, since each DDC exchange takes tens of milliseconds.
@MainActor
final class MonitorSpeakers {
    private let monitors: [ExternalMonitor]
    private var maximum: UInt16 = 100
    private var pendingLevel: Float?
    private var pendingMute: Bool?
    private var isWriting = false

    init(monitors: [ExternalMonitor]) {
        self.monitors = monitors
    }

    /// The first monitor's level and mute, or nil when it doesn't answer.
    func read() async -> (level: Float, muted: Bool)? {
        guard let channel = monitors.first?.channel, let volume = await channel.read(.speakerVolume) else { return nil }
        maximum = MonitorAudio.volumeMaximum(reported: volume.maximum)
        let mute = await channel.read(.audioMute)
        return (MonitorAudio.level(of: volume), mute?.current == VCPCode.muted)
    }

    func setLevel(_ level: Float) {
        pendingLevel = level
        drain()
    }

    func setMuted(_ muted: Bool) {
        pendingMute = muted
        drain()
    }

    private func drain() {
        guard !isWriting else { return }
        isWriting = true
        Task {
            while pendingLevel != nil || pendingMute != nil {
                if let muted = pendingMute {
                    pendingMute = nil
                    await write(.audioMute, value: muted ? VCPCode.muted : VCPCode.unmuted)
                }
                if let level = pendingLevel {
                    pendingLevel = nil
                    await write(.speakerVolume, value: MonitorAudio.value(for: level, maximum: maximum))
                }
            }
            isWriting = false
        }
    }

    private func write(_ code: VCPCode, value: UInt16) async {
        for monitor in monitors {
            await monitor.channel.write(code, value: value)
        }
    }
}
