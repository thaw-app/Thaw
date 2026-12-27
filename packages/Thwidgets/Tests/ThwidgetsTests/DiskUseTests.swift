//
//  DiskUseTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Darwin
import Foundation
import Testing
@testable import Thwidgets

struct DiskUseTests {
    private let mail = RunningApp(pid: 7, name: "Mail", path: "/Applications/Mail.app")
    private let agent = RunningApp(pid: 20, name: "Agent", path: "/Applications/Agent.app")

    private func process(_ pid: pid_t, _ path: String, read: UInt64 = 0, written: UInt64 = 0) -> AppUse.Process {
        AppUse.Process(pid: pid, path: path, disk: DiskTraffic(read: read, written: written))
    }

    @Test func `the busiest come first, by app or program, and only apps can be quit`() {
        let mailPath = "/Applications/Mail.app/Contents/MacOS/Mail"
        let before = [process(7, mailPath, read: 1_000_000_000), process(9, "/usr/bin/tool", written: 5_000_000)]
        let after = [
            process(7, mailPath, read: 1_004_000_000),
            process(8, "/Applications/Mail.app/Contents/helper", written: 2_000_000),
            process(9, "/usr/bin/tool", written: 45_000_000),
            process(20, "/Applications/Agent.app/Contents/MacOS/Agent", read: 2_000_000),
            process(21, "/usr/bin/idle", read: 10000),
        ]
        let section = DiskUse.section(
            before, after, total: DiskTraffic(read: 10_000_000, written: 60_000_000), over: .seconds(2), apps: [mail, agent], quittable: [mail]
        )
        let speed = CardContent.speed
        #expect(section.items.map(\.title) == [
            "All disks: \(speed(30_000_000)) written, \(speed(5_000_000)) read",
            "tool: \(speed(20_000_000)) written",
            "Mail: \(speed(1_000_000)) written, \(speed(2_000_000)) read",
            "Agent: \(speed(1_000_000)) read",
        ])
        #expect(section.items.map(\.actionTitle) == [nil, nil, "Quit Mail", nil])
    }

    @Test func `quiet disks and an ejected one say so`() {
        #expect(DiskTraffic(read: 5, written: 10).since(DiskTraffic(read: 9, written: 4)) == DiskTraffic(read: 0, written: 6))
        let section = DiskUse.section([], [], total: DiskTraffic(), over: .seconds(1), apps: [], quittable: [])
        #expect(section.items == [CardMenuItem(line: "The disks are quiet")])
    }

    @Test func `writing a file shows for this process and for the disks`() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "DiskUseTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: file) }
        let own = { try #require(AppUse.processes().first { $0.pid == getpid() }).disk }
        let (before, disks) = (try own(), DiskUse.total())
        #expect(FileManager.default.createFile(atPath: file.path, contents: Data(repeating: 7, count: 8_000_000)))
        let handle = try FileHandle(forWritingTo: file)
        #expect(fcntl(handle.fileDescriptor, F_FULLFSYNC) == 0)
        try handle.close()
        #expect(try own().since(before).written >= 8_000_000)
        try await wait { DiskUse.total().since(disks).written >= 8_000_000 }
    }

    @Test func `a menu that closes stops the measuring`() async {
        let task = Task { await DiskUse.section() }
        task.cancel()
        #expect(await task.value == nil)
    }
}
