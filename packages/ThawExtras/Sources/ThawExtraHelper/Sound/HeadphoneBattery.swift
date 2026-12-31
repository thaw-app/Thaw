//
//  HeadphoneBattery.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// The charge of connected Bluetooth headphones, in percent.
struct HeadphoneBattery: Equatable {
    var left: Int?
    var right: Int?
    var chargingCase: Int?
    var main: Int?

    /// Both earbuds as one number, as Apple's panel shows them.
    var headphones: Int? {
        if let left, let right { return (left + right) / 2 }
        return left ?? right ?? main
    }

    /// By Bluetooth address, or nil when the report can't be read. System Information reports the case too,
    /// and needs no Bluetooth permission.
    static func connected() async -> [String: HeadphoneBattery]? {
        let report = await CommandOutput.output(
            of: URL(filePath: "/usr/sbin/system_profiler"),
            arguments: ["SPBluetoothDataType", "-json"],
            timeout: .seconds(5)
        )
        return parse(Data(report.utf8))
    }

    static func parse(_ report: Data) -> [String: HeadphoneBattery]? {
        guard let root = try? JSONSerialization.jsonObject(with: report) as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]]
        else { return nil }
        let devices = controllers
            .flatMap { $0["device_connected"] as? [[String: Any]] ?? [] }
            .flatMap(\.values)
            .compactMap { $0 as? [String: Any] }
        var batteries: [String: HeadphoneBattery] = [:]
        for device in devices {
            guard let address = device["device_address"] as? String else { continue }
            func percent(_ key: String) -> Int? {
                (device["device_batteryLevel" + key] as? String).flatMap { Int($0.filter(\.isNumber)) }
            }
            let battery = HeadphoneBattery(
                left: percent("Left"), right: percent("Right"), chargingCase: percent("Case"), main: percent("Main")
            )
            if battery != HeadphoneBattery() { batteries[address] = battery }
        }
        return batteries
    }
}
