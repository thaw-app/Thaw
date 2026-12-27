//
//  ExternalDisk.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Darwin
import Foundation
import IOKit
import IOKit.storage

/// A disk outside the Mac, with the volumes on it that Finder shows.
struct ExternalDisk: Equatable {
    struct Volume: Equatable {
        let path: String
        let name: String
        /// The physical disk it is on, such as disk4, which for APFS isn't the one it is mounted from.
        let disk: String
        let isExternal: Bool
        /// Whether Finder shows it.
        let isShown: Bool
        /// Nil for a volume that doesn't say.
        var space: Space?
    }

    struct Space: Equatable {
        let free: UInt64
        /// What the space belongs to. The volumes of an APFS container all draw on the same.
        let pool: String
    }

    let disk: String
    var volumes: [Volume]

    /// A disk goes in the list only when the Mac says it is external, and never when it holds the running system.
    static func disks(_ volumes: [Volume]) -> [ExternalDisk] {
        let system = volumes.first { $0.path == "/" }?.disk
        guard let system else { return [] }
        let shown = volumes.filter { $0.isExternal && $0.isShown && $0.disk != system }
        return Dictionary(grouping: shown, by: \.disk)
            .map { ExternalDisk(disk: $0.key, volumes: $0.value) }
            .sorted { $0.disk.localizedStandardCompare($1.disk) == .orderedAscending }
    }

    static func section(_ disks: [ExternalDisk]) -> CardMenuSection? {
        guard !disks.isEmpty else { return nil }
        return CardMenuSection(title: "External disks", items: disks.flatMap { disk in
            disk.spaceLines.map(CardMenuItem.init(line:)) + [CardMenuItem(title: "Eject \(names(disk.volumes))", action: .eject(disk))]
        })
    }

    /// A line for each space, so what volumes share is never told twice.
    private var spaceLines: [String] {
        var pools: [String] = []
        for case let pool? in volumes.map(\.space?.pool) where !pools.contains(pool) {
            pools.append(pool)
        }
        return pools.compactMap { pool in
            let sharing = volumes.filter { $0.space?.pool == pool }
            // The kernel renews each volume's numbers by themselves, so take the least any of them promises.
            guard let free = sharing.compactMap(\.space?.free).min() else { return nil }
            return "\(Self.names(sharing)): \(CardContent.size(free, style: .file)) free\(sharing.count > 1 ? ", shared" : "")"
        }
    }

    private static func names(_ volumes: [Volume]) -> String {
        volumes.map(\.name).formatted(.list(type: .and))
    }

    /// Whether it is still connected with the same volumes, however much was written to them meanwhile.
    func isAmong(_ disks: [ExternalDisk]) -> Bool {
        disks.contains { $0.withoutSpace == withoutSpace }
    }

    private var withoutSpace: ExternalDisk {
        var disk = self
        for index in disk.volumes.indices {
            disk.volumes[index].space = nil
        }
        return disk
    }

    static func mounted() -> [ExternalDisk] {
        disks(volumes())
    }

    /// Unmounts every volume on the disk, then ejects it. The system itself says which app is in the way.
    func eject() async -> Bool {
        // The menu may have been open while the disk was swapped for another.
        guard isAmong(Self.mounted()), let volume = volumes.first else { return false }
        do {
            try await FileManager.default.unmountVolume(at: URL(filePath: volume.path), options: .allPartitionsAndEjectDisk)
            return true
        } catch {
            return false
        }
    }

    /// Asked of the kernel alone, so a server that doesn't answer can't hold it up.
    static func volumes() -> [Volume] {
        var list: UnsafeMutablePointer<statfs>?
        let count = getmntinfo_r_np(&list, MNT_NOWAIT)
        defer { free(list) }
        guard count > 0, let list else { return [] }
        return UnsafeBufferPointer(start: list, count: Int(count)).compactMap(volume)
    }

    private static func volume(_ info: statfs) -> Volume? {
        let device = string(info.f_mntfromname)
        let prefix = "/dev/"
        guard info.f_flags & UInt32(MNT_LOCAL) != 0, device.hasPrefix(prefix),
              let media = physicalMedia(of: String(device.dropFirst(prefix.count)))
        else { return nil }
        let isAPFS = string(info.f_fstypename) == "apfs"
        let path = string(info.f_mntonname)
        return Volume(
            path: path,
            name: FileManager.default.displayName(atPath: path),
            disk: media.disk,
            isExternal: media.isExternal,
            isShown: info.f_flags & UInt32(MNT_DONTBROWSE) == 0,
            space: info.f_blocks == 0 ? nil : Space(free: info.f_bavail * UInt64(info.f_bsize), pool: isAPFS ? media.container : device)
        )
    }

    /// An APFS volume's own disk is made up by the system, so the way up ends at the last whole disk.
    /// The first one is the APFS container.
    private static func physicalMedia(of name: String) -> (disk: String, container: String, isExternal: Bool)? {
        var entry = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, name))
        var found: (disk: String, container: String, isExternal: Bool)?
        while entry != 0 {
            if IOObjectConformsTo(entry, kIOMediaClass) != 0, property(kIOMediaWholeKey, of: entry) as? Bool == true,
               let disk = property(kIOBSDNameKey, of: entry) as? String
            {
                found = (disk, found?.container ?? disk, isExternal(entry))
            }
            var parent: io_registry_entry_t = 0
            let result = IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent)
            IOObjectRelease(entry)
            entry = result == KERN_SUCCESS ? parent : 0
        }
        return found
    }

    /// A disk image says File and a built-in disk Internal, so only a disk on a cable or in a slot of one is left.
    private static func isExternal(_ media: io_registry_entry_t) -> Bool {
        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        let protocols = IORegistryEntrySearchCFProperty(media, kIOServicePlane, kIOPropertyProtocolCharacteristicsKey as CFString, kCFAllocatorDefault, options)
        return (protocols as? [String: Any])?[kIOPropertyPhysicalInterconnectLocationKey] as? String == kIOPropertyExternalKey
    }

    private static func property(_ key: String, of entry: io_registry_entry_t) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func string(_ characters: some Any) -> String {
        withUnsafeBytes(of: characters) { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) ?? "" }
    }
}
