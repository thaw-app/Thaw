//
//  AppUse.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Darwin

struct RunningApp: Equatable {
    let pid: pid_t
    let name: String
    let path: String?

    /// Asks the app to quit, as its own menu does, so it can still offer to save.
    func quit() -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid), app.bundleURL?.path == path else { return false }
        return app.terminate()
    }

    /// The apps in the Dock. Finder stays out, as quitting it takes the desktop along.
    static func all() -> [RunningApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.finder" && $0.processIdentifier != getpid() }
            .map(RunningApp.init)
    }

    /// Every app a person would know by name, those that live in the menu bar included.
    static func recognizable() -> [RunningApp] {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.pathExtension == "app" }
        return recognizable(
            inDock: apps.filter { $0.activationPolicy == .regular }.map(RunningApp.init),
            others: apps.filter { $0.activationPolicy == .accessory }.map(RunningApp.init)
        )
    }

    /// Outside the Dock, the system's own parts and the helpers inside another app aren't apps to anyone.
    static func recognizable(inDock: [RunningApp], others: [RunningApp]) -> [RunningApp] {
        let folders = (inDock + others).compactMap { $0.path.map { $0 + "/" } }
        return inDock + others.filter { app in
            guard let path = app.path, !path.hasPrefix("/System/Library/") else { return false }
            return !folders.contains { path.hasPrefix($0) }
        }
    }
}

private extension RunningApp {
    init(_ app: NSRunningApplication) {
        self.init(pid: app.processIdentifier, name: app.localizedName ?? "", path: app.bundleURL?.path)
    }
}

/// Finds the app a process belongs to: the innermost one it is in, as with Simulator inside Xcode.
private struct AppIndex {
    private let mains: [pid_t: Int]
    private let folders: [(folder: String, index: Int)]

    init(_ apps: [RunningApp]) {
        mains = Dictionary(apps.indices.map { (apps[$0].pid, $0) }) { first, _ in first }
        folders = apps.indices.compactMap { index in apps[index].path.map { (folder: $0 + "/", index: index) } }
            .sorted { $0.folder.utf8.count > $1.folder.utf8.count }
    }

    func app(pid: pid_t, path: String) -> Int? {
        mains[pid] ?? folders.first { path.hasPrefix($0.folder) }?.index
    }
}

/// What the apps use, helpers inside their bundles included. Finding the helpers that live elsewhere, as the
/// pages of Safari do, takes a private call, so those aren't counted.
enum AppUse {
    static let limit = 5

    struct Process: Equatable {
        let pid: pid_t
        let path: String
        var processorTime: Duration = .zero
        var memory: UInt64 = 0
        var disk = DiskTraffic()
    }

    static func memorySection() -> CardMenuSection? {
        let use = total(processes(), of: RunningApp.all()) { Double($0.memory) }
        return section("Apps using the most memory", use) { UInt64($0).formatted(.byteCount(style: .memory)) }
    }

    /// Shares of the whole Mac, to match the card's own reading. An idle app isn't listed.
    static func processorSection(_ before: [Process], _ after: [Process], available: Duration, apps: [RunningApp]) -> CardMenuSection? {
        let use = total(after, of: apps, share(since: before, available: available)).filter { $0.use > 0 }
        return section("Apps using the most CPU", use) { $0 < 0.01 ? "Under 1%" : $0.formatted(.percent.precision(.fractionLength(0))) }
    }

    /// A process that wasn't there before started in between, so all it used counts. One that used more than
    /// fits in between is older and couldn't be read before, so its share is unknown.
    static func share(since before: [Process], available: Duration) -> (Process) -> Double {
        let times = Dictionary(before.map { ($0.pid, $0.processorTime) }) { first, _ in first }
        return { process in
            guard let earlier = times[process.pid] else { return process.processorTime <= available ? process.processorTime / available : 0 }
            return max(0, (process.processorTime - earlier) / available)
        }
    }

    static func total(_ processes: [Process], of apps: [RunningApp], _ value: (Process) -> Double) -> [(app: RunningApp, use: Double)] {
        let index = AppIndex(apps)
        var totals = [Double](repeating: 0, count: apps.count)
        for process in processes {
            if let app = index.app(pid: process.pid, path: process.path) {
                totals[app] += value(process)
            }
        }
        return zip(apps, totals).map { ($0, $1) }
    }

    /// What uses the most: an app, or whatever isn't part of one, by the name of its program.
    static func heaviest(_ processes: [Process], among apps: [RunningApp], _ value: (Process) -> Double) -> (name: String, app: RunningApp?, use: Double)? {
        struct Owner: Hashable {
            let name: String
            let pid: pid_t?
        }
        var totals: [Owner: (app: RunningApp?, use: Double)] = [:]
        for (process, owner) in zip(processes, owners(of: processes, among: apps)) {
            totals[Owner(name: owner.name, pid: owner.app?.pid), default: (owner.app, 0)].use += value(process)
        }
        return totals.max { $0.value.use < $1.value.use }.map { ($0.key.name, $0.value.app, $0.value.use) }
    }

    /// The app each process is part of, or the name of its program.
    static func owners(of processes: [Process], among apps: [RunningApp]) -> [(name: String, app: RunningApp?)] {
        let index = AppIndex(apps)
        return processes.map { process in
            if let app = index.app(pid: process.pid, path: process.path).map({ apps[$0] }) {
                return (app.name, app)
            }
            let isWebPage = process.path.contains("/com.apple.WebKit.")
            return (isWebPage ? "Web pages" : URL(filePath: process.path).lastPathComponent, nil)
        }
    }

    /// The apps the processes belong to, by name. A process no app is known for is left out.
    static func names(of pids: [pid_t]) -> [String] {
        guard !pids.isEmpty else { return [] }
        let owners = pids.compactMap { pid in
            path(of: pid).map { (pid: pid, path: $0, title: NSRunningApplication(processIdentifier: pid)?.localizedName) }
        }
        return names(of: owners, among: RunningApp.recognizable())
    }

    /// The app each process is part of, or nil for a tool.
    static func appNames(of processes: [(pid: pid_t, path: String)], among apps: [RunningApp]) -> [String?] {
        let index = AppIndex(apps)
        return processes.map { process in index.app(pid: process.pid, path: process.path).map { apps[$0].name } }
    }

    static func names(of processes: [(pid: pid_t, path: String, title: String?)], among apps: [RunningApp]) -> [String] {
        let index = AppIndex(apps)
        let names = processes.compactMap { process in
            index.app(pid: process.pid, path: process.path).map { apps[$0].name } ?? webPageApp(process.path, process.title, among: apps)
        }
        return Set(names).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Web pages play from a process of the system's, which is titled after its app, as in Safari Graphics and Media.
    private static func webPageApp(_ path: String, _ title: String?, among apps: [RunningApp]) -> String? {
        guard let title, path.contains("/com.apple.WebKit.") else { return nil }
        return apps.map(\.name).filter { title.hasPrefix($0 + " ") }.max { $0.count < $1.count }
    }

    private static func section(_ title: String, _ use: [(app: RunningApp, use: Double)], text: (Double) -> String) -> CardMenuSection? {
        guard !use.isEmpty else { return nil }
        return CardMenuSection(title: title, items: use.sorted { $0.use > $1.use }.prefix(limit).map { app, use in
            CardMenuItem(title: "\(app.name): \(text(use))", actionTitle: "Quit \(app.name)", action: .quit(app))
        })
    }

    static func pids() -> [pid_t] {
        let capacity = Int(proc_listallpids(nil, 0))
        guard capacity > 0 else { return [] }
        // Room for those that start in between.
        var pids = [pid_t](repeating: 0, count: capacity + 64)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride)))
        return Array(pids.prefix(max(0, count)))
    }

    /// The processes of this user, which are the ones the system answers for.
    static func processes() -> [Process] {
        pids().compactMap { pid in
            var usage = rusage_info_v2()
            let result = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
            }
            guard result == 0 else { return nil }
            guard let path = path(of: pid) else { return nil }
            return Process(
                pid: pid,
                path: path,
                processorTime: duration(ticks: usage.ri_user_time + usage.ri_system_time),
                memory: usage.ri_phys_footprint,
                disk: DiskTraffic(read: usage.ri_diskio_bytesread, written: usage.ri_diskio_byteswritten)
            )
        }
    }

    static func path(of pid: pid_t) -> String? {
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 4 * Int(MAXPATHLEN)) { buffer in
            let length = Int(proc_pidpath(pid, buffer.baseAddress, UInt32(buffer.count)))
            return length > 0 ? String(bytes: buffer.prefix(length), encoding: .utf8) : nil
        }
    }

    private static let timebase: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom)
    }()

    /// The kernel counts in ticks of its own clock, which on Apple silicon aren't nanoseconds.
    private static func duration(ticks: UInt64) -> Duration {
        .nanoseconds(Int64(Double(ticks) * timebase))
    }
}
