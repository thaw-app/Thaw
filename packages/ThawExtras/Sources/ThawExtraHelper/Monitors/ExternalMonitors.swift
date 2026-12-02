//
//  ExternalMonitors.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import IOKit

struct ExternalMonitor: @unchecked Sendable {
    let name: String
    let channel: DDCChannel
}

/// Pairs each display's framebuffer with its DDC channel through the display controller
/// (dispext0, dispext1) both registry paths run through. Registry order and serial numbers
/// both mislead: a monitor can leave a channel behind, and many report the same serial.
enum MonitorPairing {
    struct Framebuffer: Equatable {
        let controller: String
        let name: String
    }

    /// The channel index for each named display, for controllers that have both.
    static func pair(framebuffers: [Framebuffer], channelControllers: [String]) -> [(name: String, channel: Int)] {
        framebuffers.compactMap { framebuffer in
            channelControllers.firstIndex(of: framebuffer.controller).map { (framebuffer.name, $0) }
        }
    }

    /// The display controller a registry path runs through: the last component named dispN or dispextN.
    static func controller(inRegistryPath path: String) -> String? {
        path.split(separator: "/")
            .map { String($0.prefix { $0 != "@" && $0 != ":" }) }
            .last { $0.wholeMatch(of: /disp(ext)?\d+/) != nil }
    }
}

@MainActor
enum ExternalMonitors {
    static func connected() -> [ExternalMonitor] {
        var framebuffers: [MonitorPairing.Framebuffer] = []
        var channels: [(controller: String, entry: io_service_t)] = []
        defer { channels.forEach { IOObjectRelease($0.entry) } }

        var iterator: io_iterator_t = 0
        guard IORegistryCreateIterator(kIOMainPortDefault, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iterator)
            == KERN_SUCCESS
        else {
            return []
        }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            guard let controller = path(of: entry).flatMap(MonitorPairing.controller(inRegistryPath:)) else {
                IOObjectRelease(entry)
                continue
            }
            if IOObjectConformsTo(entry, "DCPAVServiceProxy") != 0, property(entry, "Location") as? String == "External" {
                channels.append((controller, entry))
                continue
            }
            if let name = productName(of: entry) {
                framebuffers.append(.init(controller: controller, name: name))
            }
            IOObjectRelease(entry)
        }
        let online = onlineDisplayNames()
        return MonitorPairing.pair(framebuffers: framebuffers, channelControllers: channels.map(\.controller))
            .filter { online.contains($0.name) }
            .compactMap { pair in
                DDCChannel(service: channels[pair.channel].entry).map { ExternalMonitor(name: pair.name, channel: $0) }
            }
    }

    /// Displays macOS draws on now, so a channel a disconnected monitor left behind is skipped.
    private static func onlineDisplayNames() -> Set<String> {
        Set(NSScreen.screens.map { MonitorAudio.baseName($0.localizedName) })
    }

    private static func productName(of entry: io_registry_entry_t) -> String? {
        let attributes = property(entry, "DisplayAttributes") as? [String: Any]
        let product = attributes?["ProductAttributes"] as? [String: Any]
        return product?["ProductName"] as? String
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func path(of entry: io_registry_entry_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 1024)
        guard IORegistryEntryGetPath(entry, kIOServicePlane, &buffer) == KERN_SUCCESS else { return nil }
        return String(cString: buffer)
    }
}
