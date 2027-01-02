//
//  SystemReader.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Darwin
import Foundation
import IOKit.ps
import Synchronization

/// Where samples come from: the Mac, or a stand-in in tests.
public protocol CardReader: Sendable {
    /// Forgets what a rate is measured against, so time spent hidden isn't averaged into the next reading.
    func restart() async
    /// All the cards that are due, in one trip. A card this Mac has no reading for, or not yet, is left out.
    func samples(for cards: [Card]) async -> [Card: CardSample]
    /// Whether this Mac has what the card shows. A desktop Mac has no battery.
    nonisolated func has(_ card: Card) -> Bool
    /// More about the card's last reading.
    nonisolated func report(for card: Card) -> [CardSection]
    /// What is unusual about the Mac now, as far as the card is concerned.
    nonisolated func condition(of card: Card) -> CardCondition?
    /// Yields when the card is worth reading again before its time. Nil for a card nothing is announced for.
    nonisolated func announcements(for card: Card) -> AsyncStream<Void>?
}

public extension CardReader {
    nonisolated func report(for _: Card) -> [CardSection] {
        []
    }

    nonisolated func condition(of _: Card) -> CardCondition? {
        nil
    }

    nonisolated func announcements(for _: Card) -> AsyncStream<Void>? {
        nil
    }
}

/// Reads the Mac with calls that answer from the kernel, off the main thread.
public actor SystemReader: CardReader {
    /// Taken once, as each mach_host_self() call adds a reference to the port.
    private let host = mach_host_self()
    private var dockTracker = DockTracker()
    /// Kept for a menu, which can't wait for the actor while it opens.
    private let dockReport = Mutex<[CardSection]>([])
    private var networkMeter = NetworkMeter()
    private var previousTicks: ProcessorTicks?

    public init() {}

    deinit {
        mach_port_deallocate(mach_task_self_, host)
    }

    public func restart() {
        previousTicks = ProcessorReader.ticks(host: host)
        networkMeter.restart()
        dockTracker.resume()
        _ = network()
    }

    public nonisolated func has(_ card: Card) -> Bool {
        switch card {
        case .battery: BatteryReader.source() != nil
        case .devices: !DeviceBatteryReader.devices().isEmpty
        case .cpu, .memory, .network, .storage, .dock, .audio, .ports: true
        }
    }

    public nonisolated func report(for card: Card) -> [CardSection] {
        switch card {
        case .dock: dockReport.withLock(\.self)
        case .audio: AudioWatcher.shared.report
        case .cpu, .memory, .network, .battery, .storage, .devices, .ports: []
        }
    }

    public nonisolated func announcements(for card: Card) -> AsyncStream<Void>? {
        switch card {
        case .audio: AudioWatcher.shared.outputs().signals()
        case .battery: SystemAnnouncements.stream([kIOPSNotifyPowerSource])
        case .devices: SystemAnnouncements.stream(DeviceBatteryReader.announcements)
        case .cpu: HeatWatcher.shared.changes().signals()
        case .network: NetworkWatcher.shared.changes().signals()
        case .memory, .storage, .dock, .ports: nil
        }
    }

    public nonisolated func condition(of card: Card) -> CardCondition? {
        switch card {
        case .cpu: HeatWatcher.shared.condition
        case .network: NetworkWatcher.shared.isOffline ? .offline : nil
        case .memory, .battery, .storage, .dock, .audio, .devices, .ports: nil
        }
    }

    public func samples(for cards: [Card]) async -> [Card: CardSample] {
        let displays = cards.contains(.dock) ? await DockReader.displays() : []
        var samples: [Card: CardSample] = [:]
        for card in cards {
            samples[card] = card == .dock ? dock(displays) : sample(card)
        }
        return samples
    }

    private func sample(_ card: Card) -> CardSample? {
        switch card {
        case .cpu: cpu()
        case .memory: memory()
        case .network: network()
        case .battery: BatteryReader.source().flatMap(BatteryReader.sample)
        case .storage: StorageUse.read().map { .storage(free: $0.free, total: $0.total) }
        case .audio: AudioWatcher.shared.snapshot?.sample
        case .dock: dockTracker.sample
        case .devices: .devices(DeviceBatteryReader.devices())
        case .ports: .servers(ports: LocalServer.openPorts())
        }
    }

    private func dock(_ displays: [Display]) -> CardSample {
        dockTracker.update(DockReader.snapshot(displays: displays), now: .now)
        let report = dockTracker.report
        dockReport.withLock { $0 = report }
        return dockTracker.sample
    }

    private func network() -> CardSample? {
        networkMeter.sample(NetworkReader.counters(), now: .now)
    }

    private func cpu() -> CardSample? {
        guard let now = ProcessorReader.ticks(host: host) else { return nil }
        defer { previousTicks = now }
        return previousTicks.flatMap(now.since).map { .cpu(Double($0.busy) / Double($0.total)) }
    }

    private func memory() -> CardSample? {
        MemoryUse.read(host: host).map { .memory(used: $0.used, total: ProcessInfo.processInfo.physicalMemory, isLow: MemoryReader.isLow()) }
    }
}
