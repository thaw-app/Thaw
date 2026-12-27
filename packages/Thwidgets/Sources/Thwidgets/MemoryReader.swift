//
//  MemoryReader.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Darwin
import Foundation

/// Used memory as Activity Monitor counts it, in bytes.
struct MemoryUse: Equatable {
    let apps: UInt64
    let wired: UInt64
    let compressed: UInt64

    var used: UInt64 {
        apps + wired + compressed
    }

    static func read(host: host_t) -> MemoryUse? {
        var info = vm_statistics64()
        let capacity = MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let page = UInt64(getpagesize())
        let apps = UInt64(info.internal_page_count) - min(UInt64(info.purgeable_count), UInt64(info.internal_page_count))
        return MemoryUse(apps: apps * page, wired: UInt64(info.wire_count) * page, compressed: UInt64(info.compressor_page_count) * page)
    }
}

/// What the used memory is made of. Read once, when the card's menu opens.
enum MemoryReader {
    static func section() -> CardMenuSection? {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        return MemoryUse.read(host: host).map { section($0, swap: swap()) }
    }

    static func section(_ use: MemoryUse, swap: UInt64?) -> CardMenuSection {
        let parts = [("Apps", use.apps), ("Wired", use.wired), ("Compressed", use.compressed)] + (swap.map { [("Swap used", $0)] } ?? [])
        return CardMenuSection(items: parts.map { CardMenuItem(line: "\($0): \(CardContent.size($1, style: .memory))") })
    }

    /// As the system judges it. A Mac fills its memory on purpose, so how much is used says little.
    static func isLow() -> Bool {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 && level > 1
    }

    /// Memory moved to the disk. Nil when the system doesn't say.
    static func swap() -> UInt64? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        return sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 ? usage.xsu_used : nil
    }
}

/// The startup disk's space, in bytes.
struct StorageUse: Equatable {
    let free: UInt64
    let total: UInt64

    /// statfs, as asking Foundation for the purgeable space too takes a round trip to another process.
    static func read() -> StorageUse? {
        var info = statfs()
        guard statfs("/System/Volumes/Data", &info) == 0 else { return nil }
        let block = UInt64(info.f_bsize)
        return StorageUse(free: info.f_bavail * block, total: info.f_blocks * block)
    }
}
