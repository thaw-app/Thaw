//
//  ItemsPanelBattery.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import IOKit.ps

/// The Mac's own battery, as the panel's first line says it.
nonisolated struct ItemsPanelBattery: Equatable {
    let percent: Int
    let isPluggedIn: Bool
    let isCharging: Bool
    /// Until empty, or until full while charging; nil while the system is still working it out.
    let minutes: Int?

    /// Nil for a source that isn't the Mac's battery, such as a UPS.
    init?(_ source: [String: Any]) {
        guard source[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let current = source[kIOPSCurrentCapacityKey] as? Int,
              let full = source[kIOPSMaxCapacityKey] as? Int, full > 0
        else { return nil }
        percent = current * 100 / full
        isPluggedIn = source[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        isCharging = source[kIOPSIsChargingKey] as? Bool ?? false
        let left = source[isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
        minutes = isCharging || !isPluggedIn ? left.flatMap { $0 > 0 ? $0 : nil } : nil
    }

    /// Nil on a Mac without a battery.
    static func read() -> ItemsPanelBattery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        return sources.lazy
            .compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
            .compactMap(ItemsPanelBattery.init)
            .first
    }

    var level: String {
        (Double(percent) / 100).formatted(.percent.precision(.fractionLength(0)))
    }

    /// The time left, or only what the line is about while that isn't known. The level stands at the line's end.
    var summary: String {
        guard let minutes else { return String(localized: "Battery") }
        let time = Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        return isCharging ? String(localized: "\(time) until full") : String(localized: "\(time) left")
    }

    var symbol: String {
        if isPluggedIn {
            return "battery.100percent.bolt"
        }
        return switch percent {
        case 88...: "battery.100percent"
        case 63...: "battery.75percent"
        case 38...: "battery.50percent"
        case 13...: "battery.25percent"
        default: "battery.0percent"
        }
    }
}
