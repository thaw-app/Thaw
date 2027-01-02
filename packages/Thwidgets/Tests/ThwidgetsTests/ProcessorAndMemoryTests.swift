//
//  ProcessorAndMemoryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Darwin
import Foundation
import Testing
@testable import Thwidgets

struct ProcessorReaderTests {
    private let levels = [(name: "Performance", count: 1), (name: "Efficiency", count: 2)]

    private func percent(_ share: Double) -> String {
        share.formatted(.percent.precision(.fractionLength(0)))
    }

    private func titles(_ after: [ProcessorTicks], groups: [CoreGroup] = [], graphics: GraphicsUse? = nil) -> [String] {
        let before = [ProcessorTicks](repeating: ProcessorTicks(user: 1000, system: 1000, idle: 1000), count: 3)
        return ProcessorReader.section(before, after, groups: groups, graphics: graphics, uptime: .seconds(90061)).items.map(\.title)
    }

    private var uptimeLine: String {
        "Last restart: \(Duration.seconds(90000).formatted(.units(allowed: [.days, .hours], width: .abbreviated))) ago"
    }

    @Test func `the menu splits the time by who used it and by kind of core`() {
        let after = [
            ProcessorTicks(user: 1010, system: 1010, idle: 1080),
            ProcessorTicks(user: 1030, system: 1010, idle: 1060),
            ProcessorTicks(user: 1080, system: 1010, idle: 1010),
        ]
        let groups = ProcessorReader.groups(kinds: ["E", "E", "P"], levels: levels)
        #expect(titles(after, groups: groups) == [
            "User: \(percent(0.4)), system: \(percent(0.1))",
            "Performance cores: \(percent(0.9))",
            "Efficiency cores: \(percent(0.3))",
            uptimeLine,
        ])
    }

    @Test func `counters that didn't move on or don't match say nothing`() {
        let same = [ProcessorTicks](repeating: ProcessorTicks(user: 1000, system: 1000, idle: 1000), count: 3)
        #expect(titles(same) == [uptimeLine])
        #expect(titles([]) == [uptimeLine])
        #expect(ProcessorTicks(user: 5, system: 0, idle: 100).since(ProcessorTicks(user: 6, system: 0, idle: 0)) == nil)
    }

    @Test func `cores are only grouped when each one's kind is certain`() {
        #expect(ProcessorReader.groups(kinds: ["E", "E", "P"], levels: levels) == [
            CoreGroup(name: "Performance", cores: [2]), CoreGroup(name: "Efficiency", cores: [0, 1]),
        ])
        #expect(ProcessorReader.groups(kinds: ["E", "P", "P"], levels: levels).isEmpty, "the counts differ")
        #expect(ProcessorReader.groups(kinds: ["E", "E", "M"], levels: levels).isEmpty, "a kind has no name")
        #expect(ProcessorReader.groups(kinds: ["E", "E", ""], levels: levels).isEmpty)
        #expect(ProcessorReader.groups(kinds: [], levels: levels).isEmpty)
        #expect(ProcessorReader.groups(kinds: ["P"], levels: [("Performance", 1)]).isEmpty, "one kind has nothing to tell apart")
    }

    @Test func `the graphics line needs a figure that makes sense`() throws {
        let use = try #require(GraphicsUse(["Device Utilization %": 48, "In use system memory": 1_073_741_824]))
        #expect(titles([], graphics: use).first == "GPU: \(percent(0.48)), using \(CardContent.size(1_073_741_824, style: .memory))")
        #expect(GraphicsUse(["Device Utilization %": 0])?.summary == "GPU: \(percent(0))")
        #expect(GraphicsUse(["Device Utilization %": 101]) == nil)
        #expect(GraphicsUse([:]) == nil)
    }

    @Test func `this Mac's cores all have a place in the groups`() {
        let cores = ProcessorReader.groups().flatMap(\.cores)
        #expect(cores.isEmpty || cores.sorted() == Array(0 ..< ProcessInfo.processInfo.processorCount))
    }

    @Test func `a menu that closes stops the measuring`() async {
        let task = Task { await ProcessorMeasure.take() }
        task.cancel()
        #expect(await task.value == nil)
    }
}

struct MemoryReaderTests {
    @Test func `the menu's parts add up to what the card shows`() {
        let use = MemoryUse(apps: 4 << 30, wired: 2 << 30, compressed: 1 << 30)
        #expect(use.used == 7 << 30)
        let size = { CardContent.size($0, style: .memory) }
        #expect(MemoryReader.section(use, swap: 0).items.map(\.title) == [
            "Apps: \(size(4 << 30))", "Wired: \(size(2 << 30))", "Compressed: \(size(1 << 30))", "Swap used: \(size(0))",
        ])
        #expect(MemoryReader.section(use, swap: nil).items.count == 3)
    }

    @Test func `this Mac uses some of its memory and not more than it has`() throws {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let use = try #require(MemoryUse.read(host: host))
        #expect(use.used > 0 && use.used <= ProcessInfo.processInfo.physicalMemory)
    }
}

struct ProcessorMenuTests {
    @Test func `the menus open with the overview and then the apps`() async throws {
        let processor = await MacActions().sections(for: .cpu)
        let memory = await MacActions().sections(for: .memory)
        #expect(try #require(processor.first).title == Slowdown.title)
        #expect(processor[1].title == nil)
        #expect(try #require(memory.first?.items.first).title.hasPrefix("Apps: "))
    }
}
