//
//  BatteryReader.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import IOKit
import IOKit.ps

/// The Mac's own battery, as the system describes it.
enum BatteryReader {
    static func source() -> [String: Any]? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        return sources.lazy
            .compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
            .first { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType && sample($0) != nil }
    }

    static func sample(_ source: [String: Any]) -> CardSample? {
        guard let current = source[kIOPSCurrentCapacityKey] as? Int,
              let full = source[kIOPSMaxCapacityKey] as? Int, full > 0
        else { return nil }
        return .battery(level: Double(current) / Double(full), isCharging: isCharging(source), isPluggedIn: isPluggedIn(source))
    }

    static func section() -> CardMenuSection? {
        source().flatMap { section($0, details: properties(of: "AppleSmartBattery"), pack: properties(of: "AppleSmartBatteryPack")) }
    }

    /// Only the power sources are documented. The registry fills in what they lack, and what it doesn't say is left out.
    static func section(_ source: [String: Any], details: [String: Any], pack: [String: Any] = [:]) -> CardMenuSection? {
        let lines = [
            time(source),
            health(source, details, pack),
            number("CycleCount", in: [details, pack]).map { "Cycle count: \($0)" },
        ].compactMap(\.self)
        return lines.isEmpty ? nil : CardMenuSection(items: lines.map(CardMenuItem.init(line:)))
    }

    private static func isCharging(_ source: [String: Any]) -> Bool {
        source[kIOPSIsChargingKey] as? Bool ?? false
    }

    private static func isPluggedIn(_ source: [String: Any]) -> Bool {
        source[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
    }

    /// Nil while the system is still working it out, for which it says -1.
    private static func time(_ source: [String: Any]) -> String? {
        let isCharging = isCharging(source)
        guard isCharging || !isPluggedIn(source),
              let minutes = source[isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int, minutes > 0
        else { return nil }
        let time = Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        return "\(time) \(isCharging ? "until full" : "left")"
    }

    /// The system's own word, with what is left of the capacity the battery was made for.
    private static func health(_ source: [String: Any], _ details: [String: Any], _ pack: [String: Any]) -> String? {
        let data = [details, pack].compactMap { $0["BatteryData"] as? [String: Any] }
        let full = number("FullChargeCapacity", in: data) ?? number("AppleRawMaxCapacity", in: [details, pack])
        let design = number("DesignCapacity", in: data + [details, pack])
        var parts = [source[kIOPSBatteryHealthKey] as? String].compactMap(\.self)
        if let full, let design, full > 0, design > 0, full < design * 3 / 2 {
            parts.append("\((Double(full) / Double(design)).formatted(.percent.precision(.fractionLength(0)))) of its original capacity")
        }
        return parts.isEmpty ? nil : "Health: \(parts.joined(separator: ", "))"
    }

    private static func number(_ key: String, in places: [[String: Any]]) -> Int? {
        places.lazy.compactMap { $0[key] as? Int }.first
    }

    private static func properties(of service: String) -> [String: Any] {
        let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(service))
        guard entry != 0 else { return [:] }
        defer { IOObjectRelease(entry) }
        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(entry, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS else { return [:] }
        return properties?.takeRetainedValue() as? [String: Any] ?? [:]
    }
}
