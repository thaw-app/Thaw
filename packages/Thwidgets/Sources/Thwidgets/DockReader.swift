//
//  DockReader.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import IOKit

/// Reads the Thunderbolt dock and the monitors' links from the I/O Registry. These names are not public API, so a
/// macOS update can change them; the card then says there is no dock.
enum DockReader {
    static func snapshot(displays: [Display]) -> DockSnapshot {
        // A monitor on a dock is named beside its controller, not on the link.
        let names = entries("AppleATCDPINAdapterPort") { entry -> (port: Int, name: String)? in
            guard let name = monitorName(entry), let port = parentName(entry).flatMap(port(ofController:)) else { return nil }
            return (port, name)
        }
        return DockSnapshot(
            docks: entries("IOThunderboltSwitch", dock),
            links: entries("IOPortTransportStateDisplayPort") { link($0, names: names) }.sorted { $0.id < $1.id },
            displays: displays,
            attempts: entries("AppleDCPDPTXRemotePortUFP") { entry in
                monitorName(entry).map { attempts(in: property(entry, "EventLog") as? [[String: Any]] ?? [], monitor: $0) }
            }.flatMap(\.self)
        )
    }

    /// AppKit alone knows the names people see.
    @MainActor
    static func displays() -> [Display] {
        NSScreen.screens.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let mode = CGDisplayCopyDisplayMode(id)
            else { return nil }
            return Display(
                id: "\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))-\(CGDisplaySerialNumber(id))",
                name: screen.localizedName,
                width: mode.pixelWidth,
                height: mode.pixelHeight,
                hertz: Int(mode.refreshRate.rounded())
            )
        }
    }

    private static func dock(_ entry: io_registry_entry_t) -> Dock? {
        // The Mac's own ports have route 0.
        guard let route = number(entry, "Route String"), route.uint64Value != 0, let id = number(entry, "UID") else { return nil }
        return Dock(
            id: id.uint64Value,
            name: string(entry, "Device Model Name") ?? "Thunderbolt device",
            firmware: number(entry, "ROM Version").map { String($0.intValue, radix: 16) } ?? "unknown"
        )
    }

    private static func link(_ entry: io_registry_entry_t, names: [(port: Int, name: String)]) -> VideoLink? {
        guard let sinks = number(entry, "SinkCount"), sinks.intValue > 0 else { return nil }
        let port = number(entry, "ParentBuiltInPortNumber")?.intValue ?? 0
        let type = string(entry, "ParentBuiltInPortTypeDescription") ?? "Port"
        let isOnDock = number(entry, "Tunneled")?.boolValue ?? false
        let rate = string(entry, "LinkRateDescription")
        let lanes = rate == "No Link" ? 0 : number(entry, "LaneCount")?.intValue ?? 0
        return VideoLink(
            id: string(entry, "TransportDescription") ?? "\(type)@\(port)",
            monitor: string(entry, "ProductName") ?? (isOnDock ? names.first { $0.port == port }?.name : nil),
            port: type == "HDMI" ? "HDMI" : "\(type) port \(port)",
            isOnDock: isOnDock,
            lanes: lanes,
            rate: lanes > 0 ? rate : nil
        )
    }

    static func attempts(in log: [[String: Any]], monitor: String) -> [LinkAttempt] {
        log.compactMap { event in
            guard let payload = event["EventPayload"] as? [String: Any],
                  payload["State"] as? String == "LinkRate",
                  let rate = payload["Value"] as? NSNumber, rate.intValue > 0,
                  let time = event["EventTime"] as? NSNumber
            else { return nil }
            return LinkAttempt(monitor: monitor, time: time.uint64Value)
        }
    }

    private static func monitorName(_ entry: io_registry_entry_t) -> String? {
        (property(entry, "DisplayHints") as? [String: Any])?["ProductName"] as? String
    }

    /// Controllers are named atc0, atc1 and so on, for ports 1, 2 and so on.
    static func port(ofController name: String) -> Int? {
        guard name.hasPrefix("atc") else { return nil }
        return Int(name.dropFirst(3).prefix { $0.isNumber }).map { $0 + 1 }
    }

    private static func parentName(_ entry: io_registry_entry_t) -> String? {
        var parent: io_registry_entry_t = 0
        guard IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(parent) }
        var buffer = [CChar](repeating: 0, count: MemoryLayout<io_name_t>.size)
        guard IORegistryEntryGetName(parent, &buffer) == KERN_SUCCESS else { return nil }
        return String(bytes: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), encoding: .utf8)
    }

    private static func entries<Value>(_ className: String, _ transform: (io_registry_entry_t) -> Value?) -> [Value] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var values: [Value] = []
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            if let value = transform(entry) {
                values.append(value)
            }
            IOObjectRelease(entry)
        }
        return values
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func number(_ entry: io_registry_entry_t, _ key: String) -> NSNumber? {
        property(entry, key) as? NSNumber
    }

    private static func string(_ entry: io_registry_entry_t, _ key: String) -> String? {
        (property(entry, key) as? String).flatMap { $0.isEmpty ? nil : $0 }
    }
}
