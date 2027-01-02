//
//  StatusIconLiveSampler.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation
import Network
import Thwidgets

/// Reads what the icon shows every 2 seconds and publishes it as StatusIconSamples.
/// The volume isn't read on that schedule: CoreAudio announces its changes, and the live widgets pass them on.
@MainActor
final class StatusIconLiveSampler: ObservableObject {
    @Published private(set) var samples = StatusIconSamples.unread

    /// What to read. A reading the icon doesn't use costs time and changes nothing.
    var readings: Set<StatusIconReading> = [] {
        didSet {
            if readings != oldValue, isRunning {
                startReading()
                followVolume()
            }
        }
    }

    private var readTask: Task<Void, Never>?
    private var networkTask: Task<Void, Never>?
    private var audioTask: Task<Void, Never>?
    private var volumeTask: Task<Void, Never>?
    private let reader = SystemReader()
    private let soundOutputs: () -> AsyncStream<SoundOutput?>
    private let defaultOutput: @Sendable () -> StatusIconAudioOutput?

    /// Tests pass outputs of their own.
    init(
        soundOutputs: @escaping () -> AsyncStream<SoundOutput?> = SoundOutput.updates,
        defaultOutput: @escaping @Sendable () -> StatusIconAudioOutput? = { AudioOutputSource.defaultOutput() }
    ) {
        self.soundOutputs = soundOutputs
        self.defaultOutput = defaultOutput
    }

    var isRunning: Bool {
        networkTask != nil
    }

    func start() {
        guard !isRunning else { return }
        samples.network = .unknown
        networkTask = Task { [weak self] in
            for await path in NWPathMonitor() {
                guard !Task.isCancelled, let self else { return }
                // availableInterfaces includes idle radios. Only interfaces
                // actually used by the default path describe this connection.
                samples.network = StatusIconNetwork(
                    status: path.status,
                    usedInterfaces: [.wiredEthernet, .wifi, .cellular, .other].filter { path.usesInterfaceType($0) }
                )
            }
        }
        startReading()
        followVolume()
    }

    /// An audio read that is still running can't be interrupted, so audioTask stays until it ends.
    func stop() {
        readTask?.cancel()
        readTask = nil
        networkTask?.cancel()
        networkTask = nil
        volumeTask?.cancel()
        volumeTask = nil
    }

    /// Listens only while the icon shows the volume.
    private func followVolume() {
        guard readings.contains(.volume) else {
            volumeTask?.cancel()
            volumeTask = nil
            return
        }
        guard volumeTask == nil else { return }
        volumeTask = Task { [weak self, outputs = soundOutputs()] in
            for await output in outputs {
                guard !Task.isCancelled, let self else { return }
                absorb(output)
            }
        }
    }

    /// A muted output lights nothing, and one the Mac can't turn down plays at full.
    private func absorb(_ output: SoundOutput?) {
        var next = samples
        (next.volume, next.volumeState) = switch output {
        case nil: (0, .noOutput)
        case let output? where output.isMuted: (0, .muted)
        case let output?: output.volume.map { ($0, nil) } ?? (1, .fixed)
        }
        if next != samples {
            samples = next
        }
    }

    private func startReading() {
        let readings = readings.subtracting([.volume])
        readTask?.cancel()
        readTask = nil
        guard !readings.isEmpty else { return }
        readTask = Task { [weak self, readings, reader] in
            if readings.contains(.cpu) {
                // The processor's use is measured between two moments, and the rest needn't wait for the second.
                await reader.restart()
                let values = await Self.read(readings.subtracting([.cpu]), from: reader)
                guard !Task.isCancelled else { return }
                self?.absorb(values)
                try? await Task.sleep(for: .milliseconds(300))
            }
            while !Task.isCancelled {
                let values = await Self.read(readings, from: reader)
                guard !Task.isCancelled, let self else { return }
                absorb(values)
                if readings.contains(.audioOutput) {
                    readAudioOutput()
                }
                // The leeway lets the system wake the app once for this and the live widgets.
                try? await Task.sleep(for: .seconds(2), tolerance: .milliseconds(500))
            }
        }
    }

    private struct Values {
        var wifi: Double?
        var cpu: Double?
        var battery: (level: Double, isCharging: Bool, hasBattery: Bool)?
    }

    /// Off the main actor: asking for the Wi-Fi strength waits on another process.
    @concurrent
    private nonisolated static func read(_ readings: Set<StatusIconReading>, from reader: SystemReader) async -> Values {
        var values = Values()
        if readings.contains(.wifi) {
            values.wifi = WiFiSource().rssi().map { (Double($0 + 100) / 70).clamped(to: 0 ... 1) } ?? 0
        }
        if readings.contains(.battery) {
            values.battery = BatteryLevelSource.reading()
        }
        if readings.contains(.cpu), case let .cpu(busy) = await reader.samples(for: [.cpu])[.cpu] {
            values.cpu = busy
        }
        return values
    }

    /// Assembled first and assigned once: each change to samples is a separate delivery.
    private func absorb(_ values: Values) {
        var next = samples
        if let battery = values.battery {
            next.battery = battery.level
            next.isCharging = battery.isCharging
            next.hasBattery = battery.hasBattery
            next.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        next.wifi = values.wifi ?? next.wifi
        next.cpu = values.cpu ?? next.cpu
        if next != samples {
            samples = next
        }
    }

    /// A sleeping Bluetooth device can make CoreAudio slow to answer, so it's read off the main actor and by itself.
    /// A read still running is left to finish, so a slow device can't pile them up or starve the reading.
    private func readAudioOutput() {
        guard audioTask == nil else { return }
        audioTask = Task { [weak self, defaultOutput] in
            let output = await Task.detached { defaultOutput() }.value
            guard let self else { return }
            audioTask = nil
            if isRunning, samples.audioOutput != output {
                samples.audioOutput = output
            }
        }
    }
}
