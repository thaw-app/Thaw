//
//  Card.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

public enum Card: String, CaseIterable, Identifiable, Sendable {
    case cpu
    case memory
    case network
    case battery
    case storage
    case dock
    case audio
    /// The batteries of what is connected to the Mac.
    case devices
    /// The servers that run on this Mac.
    case ports

    public var id: String {
        rawValue
    }

    public var title: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "Memory"
        case .network: "Network"
        case .battery: "Battery"
        case .storage: "Storage"
        case .dock: "Dock"
        case .audio: "Audio"
        case .devices: "Device batteries"
        case .ports: "Ports"
        }
    }

    var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .network: "network"
        case .battery: "battery.75percent"
        case .storage: "internaldrive"
        case .dock: "cable.connector"
        case .audio: "speaker.wave.2.fill"
        case .devices: "battery.100percent.circle"
        case .ports: "server.rack"
        }
    }

    /// Whether a reading is measured between two moments.
    var isRate: Bool {
        self == .cpu || self == .network
    }

    /// Whether what the card shows can be connected and removed, so the card comes and goes with it.
    var isRemovable: Bool {
        self == .devices
    }

    /// How long a reading stays good. A slow value is not worth waking up for, and nil waits for an announcement.
    var interval: Duration? {
        switch self {
        case .cpu, .network, .audio: .seconds(2)
        case .memory: .seconds(4)
        case .dock: .seconds(6)
        case .battery, .storage: .seconds(60)
        // Nothing announces a server, and looking for them goes through every process.
        case .ports: .seconds(30)
        case .devices: nil
        }
    }

    /// Whether a card nobody can see is still read now and then. The system announces every change of the others.
    var isSampledUnseen: Bool {
        switch self {
        case .cpu, .memory, .network, .storage, .dock, .ports: true
        case .battery, .audio, .devices: false
        }
    }

    /// What its menu bar item is called, for the system and for an app that arranges the menu bar.
    public var itemIdentifier: String {
        "Thaw.Card.\(rawValue)"
    }
}

public enum CardPlacement: String, CaseIterable, Codable, Sendable {
    case off
    case menuBar
    /// Saved under its first name, so earlier choices still count.
    case window = "launcher"
    case both

    /// What the settings offer. A saved choice outside it still counts.
    static let offered: [CardPlacement] = [.off, .menuBar]

    public var title: String {
        switch self {
        case .off: "Off"
        case .menuBar: "Menu bar"
        case .window: "Window"
        case .both: "Both"
        }
    }

    public func shows(on surface: CardSurface) -> Bool {
        switch self {
        case .off: false
        case .menuBar: surface == .menuBar
        case .window: surface == .window
        case .both: true
        }
    }
}

public enum CardSurface: Sendable {
    case menuBar
    case window
}
