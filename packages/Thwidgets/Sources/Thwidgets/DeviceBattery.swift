//
//  DeviceBattery.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import IOKit.ps

/// A connected accessory with a battery, or with several, as earbuds and their case have.
public struct DeviceBattery: Equatable, Sendable {
    enum Kind: Equatable {
        case headphones
        case mouse
        case keyboard
        case trackpad
        case gameController
        case speaker
        case stylus
        case other
    }

    enum Place: Int, Comparable {
        case whole
        case left
        case right
        case chargingCase

        static func < (one: Place, other: Place) -> Bool {
            one.rawValue < other.rawValue
        }
    }

    struct Part: Equatable {
        let place: Place
        let percent: Int
        let isCharging: Bool
        /// Where macOS starts to warn about this battery.
        var lowPercent = 20

        var isLow: Bool {
            percent <= lowPercent && !isCharging
        }
    }

    let id: String
    let name: String
    let kind: Kind
    let parts: [Part]
}

extension DeviceBattery {
    /// The accessories among the power sources. Earbuds and their case are separate sources of one group.
    static func devices(_ sources: [[String: Any]]) -> [DeviceBattery] {
        let accessories = sources.filter { $0[kIOPSTypeKey] as? String == "Accessory Source" && $0[kIOPSIsPresentKey] as? Bool != false }
        return Dictionary(grouping: accessories, by: identifier)
            .compactMap { DeviceBattery(id: $0, sources: $1) }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    /// Named after the thing itself where there is one, and after its case otherwise.
    private init?(id: String, sources: [[String: Any]]) {
        guard let main = sources.first(where: { Self.place($0) != .chargingCase }) ?? sources.first else { return nil }
        let parts = sources.flatMap(Self.parts).sorted { $0.place < $1.place }
        guard !parts.isEmpty else { return nil }
        self.id = id
        name = main[kIOPSNameKey] as? String ?? "Device"
        kind = Kind(category: main["Accessory Category"] as? String ?? "")
        self.parts = parts
    }

    private static func identifier(_ source: [String: Any]) -> String {
        let keys = ["Group Identifier", "Accessory Identifier", kIOPSNameKey]
        return keys.lazy.compactMap { source[$0] as? String }.first { !$0.isEmpty } ?? ""
    }

    /// Two earbuds with the same charge come as one source, with each of them inside.
    private static func parts(_ source: [String: Any]) -> [Part] {
        let inner = (source["Combined Parts"] as? [[String: Any]] ?? []).compactMap(part)
        return inner.isEmpty ? [part(source)].compactMap(\.self) : inner
    }

    private static func part(_ source: [String: Any]) -> Part? {
        guard let current = source[kIOPSCurrentCapacityKey] as? Int, let full = source[kIOPSMaxCapacityKey] as? Int, full > 0 else { return nil }
        return Part(
            place: place(source),
            percent: Int((min(max(Double(current) / Double(full), 0), 1) * 100).rounded()),
            isCharging: source[kIOPSIsChargingKey] as? Bool == true || source[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
            lowPercent: source["Low Warn Level"] as? Int ?? 20
        )
    }

    private static func place(_ source: [String: Any]) -> Place {
        switch source["Part Identifier"] as? String {
        case "Left": .left
        case "Right": .right
        case "Case": .chargingCase
        default: .whole
        }
    }
}

extension DeviceBattery {
    /// The battery to look at first: one that charges takes care of itself.
    static func lowest(_ devices: [DeviceBattery]) -> (device: DeviceBattery, part: Part)? {
        devices.flatMap { device in device.parts.map { (device: device, part: $0) } }
            .min { ($0.part.isCharging ? 1 : 0, $0.part.percent) < ($1.part.isCharging ? 1 : 0, $1.part.percent) }
    }

    /// The low ones, by name of their own, so earbuds that run low are news even when their case already was.
    static func low(_ devices: [DeviceBattery]) -> Set<String> {
        Set(devices.flatMap { device in
            device.parts.filter(\.isLow).map { $0.place == .chargingCase ? "\(device.id) case" : device.id }
        })
    }

    static func section(_ devices: [DeviceBattery]) -> CardMenuSection? {
        devices.isEmpty ? nil : CardMenuSection(items: devices.map { CardMenuItem(line: $0.summary) })
    }

    /// A lone battery needs no name of its own, and a lone case has it in the device's.
    func name(of part: Part) -> String {
        guard let place = part.place.title, parts.count > 1 || part.place != .chargingCase else { return name }
        return "\(name), \(place)"
    }

    private var summary: String {
        guard parts.count > 1 else { return parts.map { "\(name(of: $0)): \($0.text)" }.joined() }
        return "\(name): \(parts.map { [$0.place.title, $0.text].compactMap(\.self).joined(separator: " ") }.joined(separator: ", "))"
    }
}

private extension DeviceBattery.Part {
    var text: String {
        isCharging && percent < 100 ? "\(percent)% (charging)" : "\(percent)%"
    }
}

private extension DeviceBattery.Place {
    var title: String? {
        switch self {
        case .whole: nil
        case .left: "left"
        case .right: "right"
        case .chargingCase: "case"
        }
    }
}

extension DeviceBattery.Kind {
    /// The system's words, which are not documented. A new one is a device like any other.
    init(category: String) {
        let kinds: [(word: String, kind: Self)] = [
            ("head", .headphones), ("audio", .headphones), ("mouse", .mouse), ("keyboard", .keyboard), ("trackpad", .trackpad),
            ("controller", .gameController), ("speaker", .speaker), ("stylus", .stylus), ("pencil", .stylus),
        ]
        self = kinds.first { category.localizedCaseInsensitiveContains($0.word) }?.kind ?? .other
    }

    var symbol: String {
        switch self {
        case .headphones: "headphones"
        case .mouse: "computermouse.fill"
        case .keyboard: "keyboard.fill"
        case .trackpad: "rectangle.and.hand.point.up.left.fill"
        case .gameController: "gamecontroller.fill"
        case .speaker: "hifispeaker.fill"
        case .stylus: "applepencil"
        case .other: Card.devices.symbol
        }
    }
}
