//
//  ProcessTable.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Darwin
import Foundation

/// Reads another process's parent and state from the kernel, which answers even before AppKit has
/// noticed that an app quit.
public enum ProcessTable {
    public struct Entry: Equatable, Sendable {
        public var parentProcessIdentifier: pid_t
        public var isZombie: Bool

        public init(parentProcessIdentifier: pid_t, isZombie: Bool) {
            self.parentProcessIdentifier = parentProcessIdentifier
            self.isZombie = isZombie
        }
    }

    /// The process's kernel entry, or nil when no such process exists.
    public static func entry(for processIdentifier: pid_t) -> Entry? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, processIdentifier]
        guard sysctl(&name, u_int(name.count), &info, &size, nil, 0) == 0, size > 0 else {
            return nil
        }
        return Entry(
            parentProcessIdentifier: info.kp_eproc.e_ppid,
            isZombie: Int32(info.kp_proc.p_stat) == SZOMB
        )
    }

    /// True while the process exists and has not exited.
    public static func isRunning(_ processIdentifier: pid_t) -> Bool {
        entry(for: processIdentifier).map { !$0.isZombie } ?? false
    }

    /// The process's launch arguments, the executable first, or nil when the kernel won't give them,
    /// as for another user's process.
    public static func arguments(for processIdentifier: pid_t) -> [String]? {
        var name: [Int32] = [CTL_KERN, KERN_PROCARGS2, processIdentifier]
        var size = 0
        guard sysctl(&name, u_int(name.count), nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&name, u_int(name.count), &buffer, &size, nil, 0) == 0 else { return nil }
        return arguments(inProcArgs: Array(buffer.prefix(size)))
    }

    /// Reads a KERN_PROCARGS2 buffer: the argument count, the executable's path, padding, then the
    /// arguments, each ending in a zero byte.
    private static func arguments(inProcArgs buffer: [UInt8]) -> [String]? {
        let countSize = MemoryLayout<Int32>.size
        guard buffer.count > countSize else { return nil }
        let count = buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        var index = countSize
        while index < buffer.count, buffer[index] != 0 {
            index += 1
        }
        while index < buffer.count, buffer[index] == 0 {
            index += 1
        }
        var arguments: [String] = []
        while arguments.count < Int(count), index < buffer.count {
            let end = buffer[index...].firstIndex(of: 0) ?? buffer.count
            arguments.append(String(bytes: buffer[index ..< end], encoding: .utf8) ?? "")
            index = end + 1
        }
        return arguments
    }
}
