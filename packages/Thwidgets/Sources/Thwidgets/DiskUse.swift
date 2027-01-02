//
//  DiskUse.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import IOKit

/// Bytes read from the disks and written to them.
struct DiskTraffic: Equatable {
    var read: UInt64 = 0
    var written: UInt64 = 0

    static func += (sum: inout Self, other: Self) {
        sum.read += other.read
        sum.written += other.written
    }

    /// A counter that went back, as when a disk is ejected, counts as no traffic.
    func since(_ earlier: Self) -> Self {
        Self(read: read - min(read, earlier.read), written: written - min(written, earlier.written))
    }

    /// Nil when it is too little to tell.
    func summary(over time: Duration) -> String? {
        let seconds = time / .seconds(1)
        let parts = [(written, "written"), (read, "read")].compactMap { bytes, word in
            let speed = Double(bytes) / seconds
            return speed < Self.least ? nil : "\(CardContent.speed(speed)) \(word)"
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// Bytes a second. Something always writes a little.
    private static let least = 50000.0
}

/// What reads and writes, measured between two moments as the storage card's menu opens.
enum DiskUse {
    private static let measuringTime = Duration.seconds(1)

    /// Nil when the menu closed before the second moment.
    static func section() async -> CardMenuSection? {
        let clock = ContinuousClock()
        let start = clock.now
        let (disks, processes) = (total(), AppUse.processes())
        do {
            try await Task.sleep(for: measuringTime)
        } catch {
            return nil
        }
        return section(
            processes,
            AppUse.processes(),
            total: total().since(disks),
            over: clock.now - start,
            apps: RunningApp.recognizable(),
            quittable: RunningApp.all()
        )
    }

    /// The total comes first, as it also has the work of macOS itself, which isn't told by process.
    static func section(
        _ before: [AppUse.Process],
        _ after: [AppUse.Process],
        total: DiskTraffic,
        over time: Duration,
        apps: [RunningApp],
        quittable: [RunningApp]
    ) -> CardMenuSection {
        let earlier = Dictionary(before.map { ($0.pid, $0.disk) }) { first, _ in first }
        var traffic: [String: (app: RunningApp?, disk: DiskTraffic)] = [:]
        for (process, owner) in zip(after, AppUse.owners(of: after, among: apps)) {
            traffic[owner.name, default: (owner.app, DiskTraffic())].disk += process.disk.since(earlier[process.pid] ?? DiskTraffic())
        }
        let busiest = traffic.sorted { $0.value.disk.read + $0.value.disk.written > $1.value.disk.read + $1.value.disk.written }
        let users = busiest.compactMap { name, use -> CardMenuItem? in
            guard let summary = use.disk.summary(over: time) else { return nil }
            let app = use.app.flatMap { quittable.contains($0) ? $0 : nil }
            return CardMenuItem(title: "\(name): \(summary)", actionTitle: app.map { "Quit \($0.name)" }, action: app.map(CardAction.quit))
        }
        let all = CardMenuItem(line: total.summary(over: time).map { "All disks: \($0)" } ?? "The disks are quiet")
        return CardMenuSection(title: "Disk activity", items: [all] + users.prefix(AppUse.limit))
    }

    /// What all the disks have moved since they were connected.
    static func total() -> DiskTraffic {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else { return DiskTraffic() }
        defer { IOObjectRelease(iterator) }
        var sum = DiskTraffic()
        while case let driver = IOIteratorNext(iterator), driver != 0 {
            defer { IOObjectRelease(driver) }
            let statistics = IORegistryEntryCreateCFProperty(driver, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]
            let bytes = { (key: String) in (statistics?[key] as? NSNumber)?.uint64Value ?? 0 }
            sum += DiskTraffic(read: bytes("Bytes (Read)"), written: bytes("Bytes (Write)"))
        }
        return sum
    }
}
