//
//  ProcessorReader.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Darwin
import Foundation
import IOKit

/// What the processor's cores have counted since the Mac started, one core or several together.
struct ProcessorTicks: Equatable {
    var user: UInt64 = 0
    var system: UInt64 = 0
    var idle: UInt64 = 0

    var busy: UInt64 {
        user + system
    }

    var total: UInt64 {
        busy + idle
    }

    static func + (one: Self, other: Self) -> Self {
        Self(user: one.user + other.user, system: one.system + other.system, idle: one.idle + other.idle)
    }

    /// Nil when the counters didn't move on, as after one of them started over.
    func since(_ earlier: Self) -> Self? {
        guard total > earlier.total, user >= earlier.user, system >= earlier.system, idle >= earlier.idle else { return nil }
        return Self(user: user - earlier.user, system: system - earlier.system, idle: idle - earlier.idle)
    }
}

/// The cores of one kind, by their place in the kernel's list.
struct CoreGroup: Equatable {
    let name: String
    let cores: [Int]
}

/// Reads the processor. The card only takes the total. The rest is read once, when its menu opens.
enum ProcessorReader {
    /// Read per core: the call for the totals is rate limited and repeats its last answer when asked again too soon.
    static func ticks(host: host_t) -> ProcessorTicks? {
        withCores(host) { cores in cores.indices.reduce(ProcessorTicks()) { $0 + cores[$1] } }
    }

    static func cores(host: host_t) -> [ProcessorTicks] {
        withCores(host, Array.init) ?? []
    }

    static func section(_ measure: ProcessorMeasure) -> CardMenuSection {
        section(measure.coresBefore, measure.coresAfter, groups: groups(), graphics: measure.graphics, uptime: uptime())
    }

    static func section(
        _ before: [ProcessorTicks],
        _ after: [ProcessorTicks],
        groups: [CoreGroup],
        graphics: GraphicsUse?,
        uptime: Duration
    ) -> CardMenuSection {
        var lines: [String] = []
        if before.count == after.count {
            if let all = use(before, after, of: Array(after.indices)) {
                lines.append("User: \(share(all.user, of: all)), system: \(share(all.system, of: all))")
            }
            lines += groups.compactMap { group in
                use(before, after, of: group.cores).map { "\(group.name) cores: \(share($0.busy, of: $0))" }
            }
        }
        if let graphics {
            lines.append(graphics.summary)
        }
        lines.append("Last restart: \(uptime.formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 2))) ago")
        return CardMenuSection(items: lines.map(CardMenuItem.init(line:)))
    }

    /// Empty unless each core's kind is known for certain, and when all are of one kind.
    static func groups(kinds: [String], levels: [(name: String, count: Int)]) -> [CoreGroup] {
        let groups = levels.map { level in
            CoreGroup(name: level.name, cores: kinds.indices.filter { !kinds[$0].isEmpty && level.name.hasPrefix(kinds[$0]) })
        }
        guard groups.count > 1, groups.reduce(0, { $0 + $1.cores.count }) == kinds.count,
              zip(groups, levels).allSatisfy({ $0.cores.count == $1.count })
        else { return [] }
        return groups
    }

    private static func use(_ before: [ProcessorTicks], _ after: [ProcessorTicks], of cores: [Int]) -> ProcessorTicks? {
        guard cores.allSatisfy(after.indices.contains) else { return nil }
        let sum = { (ticks: [ProcessorTicks]) in cores.reduce(ProcessorTicks()) { $0 + ticks[$1] } }
        return sum(after).since(sum(before))
    }

    private static func share(_ part: UInt64, of ticks: ProcessorTicks) -> String {
        (Double(part) / Double(ticks.total)).formatted(.percent.precision(.fractionLength(0)))
    }

    /// Time asleep counts, as it does to a person.
    private static func uptime() -> Duration {
        .nanoseconds(Int64(clamping: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)))
    }

    /// The kernel's own answer without a copy of it, as the card asks every other second.
    private static func withCores<Result>(_ host: host_t, _ body: (LazyMapSequence<Range<Int>, ProcessorTicks>) -> Result) -> Result? {
        var cores: natural_t = 0
        var info: processor_info_array_t?
        var count: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cores, &info, &count) == KERN_SUCCESS, let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), vm_size_t(count) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        let states = Int(CPU_STATE_MAX)
        return body((0 ..< Int(count) / states).lazy.map { core in
            let ticks = { (state: Int32) in UInt64(UInt32(bitPattern: info[core * states + Int(state)])) }
            return ProcessorTicks(user: ticks(CPU_STATE_USER) + ticks(CPU_STATE_NICE), system: ticks(CPU_STATE_SYSTEM), idle: ticks(CPU_STATE_IDLE))
        })
    }
}

extension ProcessorReader {
    static func groups() -> [CoreGroup] {
        groups(kinds: coreKinds(), levels: levels())
    }

    /// The kinds of core this Mac has, by the names the system gives them.
    private static func levels() -> [(name: String, count: Int)] {
        (0 ..< (number("hw.nperflevels") ?? 0)).compactMap { level in
            guard let name = text("hw.perflevel\(level).name"), let count = number("hw.perflevel\(level).logicalcpu") else { return nil }
            return (name, count)
        }
    }

    /// The letter of each core's kind, in the kernel's order. Empty when a core is missing from the device tree.
    private static func coreKinds() -> [String] {
        let cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        guard cpus != 0 else { return [] }
        defer { IOObjectRelease(cpus) }
        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(cpus, "IODeviceTree", &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var kinds: [Int: String] = [:]
        while case let core = IOIteratorNext(iterator), core != 0 {
            defer { IOObjectRelease(core) }
            guard let id = data("cpu-id", of: core)?.first, let kind = data("cluster-type", of: core) else { continue }
            kinds[Int(id)] = String(bytes: kind.prefix { $0 != 0 }, encoding: .utf8)
        }
        return kinds.keys.sorted() == Array(0 ..< kinds.count) ? kinds.sorted { $0.key < $1.key }.map(\.value) : []
    }

    private static func data(_ key: String, of entry: io_registry_entry_t) -> Data? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data
    }

    private static func number(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? Int(value) : nil
    }

    private static func text(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return nil }
        return String(bytes: bytes.prefix { $0 != 0 }, encoding: .utf8)
    }
}

/// How busy the graphics are, as their driver last worked out.
struct GraphicsUse: Equatable {
    let busy: Double
    let memory: UInt64?

    var summary: String {
        let share = "GPU: \(busy.formatted(.percent.precision(.fractionLength(0))))"
        return memory.map { "\(share), using \(CardContent.size($0, style: .memory))" } ?? share
    }

    /// Nil when the driver doesn't say, as its figures aren't documented.
    init?(_ statistics: [String: Any]) {
        guard let percent = statistics["Device Utilization %"] as? Int, (0 ... 100).contains(percent) else { return nil }
        busy = Double(percent) / 100
        memory = (statistics["In use system memory"] as? Int).flatMap { $0 > 0 ? UInt64($0) : nil }
    }

    /// The busiest, on a Mac with more than one.
    static func read() -> GraphicsUse? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var found: [GraphicsUse] = []
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            let statistics = IORegistryEntryCreateCFProperty(entry, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            (statistics as? [String: Any]).flatMap(GraphicsUse.init).map { found.append($0) }
        }
        return found.max { $0.busy < $1.busy }
    }
}
