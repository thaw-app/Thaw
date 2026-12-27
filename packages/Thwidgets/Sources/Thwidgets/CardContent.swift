//
//  CardContent.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// One raw reading.
public enum CardSample: Equatable, Sendable {
    /// The share of all processor time in use, 0 to 1.
    case cpu(Double)
    case memory(used: UInt64, total: UInt64, isLow: Bool = false)
    /// Bytes a second.
    case network(down: Double, up: Double)
    /// Plugged in without charging is a full battery, one held at a limit, or a charger too weak to fill it.
    case battery(level: Double, isCharging: Bool, isPluggedIn: Bool = false)
    case storage(free: UInt64, total: UInt64)
    /// The dock's name if one is connected, the monitors with a picture on any port, and a monitor that gets none.
    case dock(name: String?, monitors: Int, failing: String?)
    /// No volume means the output doesn't let the Mac change it.
    case audio(output: String?, volume: Double?, isMuted: Bool)
    case devices([DeviceBattery])
    /// The port of each server, in order.
    case servers(ports: [UInt16])
}

/// What a card draws, rounded to what can be seen, so equal content means there is nothing to redraw.
public struct CardContent: Equatable, Sendable {
    public enum Graphic: Equatable, Sendable {
        /// Percentages, oldest first.
        case chart([Int])
        /// A percentage.
        case gauge(Int)
        case status(isProblem: Bool)
    }

    public var value: String
    public var detail: String
    /// The value where there is little room.
    var shortValue: String
    /// Whether an item that shows only when needed is needed.
    var needsAttention: Bool
    let condition: CardCondition?
    /// What the card shows itself for when it changes.
    let peekState: PeekState?
    /// In place of the card's own symbol.
    private(set) var symbol: String?
    /// Speeds in KB/s behind a chart that is drawn to their peak.
    private var speeds: [Int] = []
    public var graphic: Graphic
    /// The numbers behind the text, with how far one has to move to be worth a new drawing where there is little room.
    private var figures: [Int] = []
    private var tolerance = Tolerance.none

    private enum Tolerance: Equatable {
        case none
        case points(Int)
        /// A quarter, and at least 50 KB/s.
        case speed
    }

    static let historyLength = 30
    /// The least a full chart stands for, so background chatter doesn't look like a download.
    private static let smallestPeak = 100

    /// The content for a sample, continuing the chart in previous.
    package init(_ sample: CardSample, after previous: CardContent?, condition: CardCondition? = nil) {
        needsAttention = sample.needsAttention
        self.condition = condition
        peekState = PeekState(sample, condition: condition)
        value = ""
        shortValue = ""
        detail = ""
        graphic = .status(isProblem: false)
        switch sample {
        case let .cpu(busy): showProcessor(busy, after: previous)
        case let .memory(used, total, _): showMemory(used: used, total: total)
        case let .network(down, up): showNetwork(down: down, up: up, after: previous)
        case let .battery(level, isCharging, isPluggedIn): showBattery(level, isCharging: isCharging, isPluggedIn: isPluggedIn)
        case let .storage(free, total): showStorage(free: free, total: total)
        case let .dock(name, monitors, failing): showDock(name, monitors: monitors, failing: failing)
        case let .audio(output, volume, isMuted): showAudio(output, volume: volume, isMuted: isMuted)
        case let .devices(devices): showDevices(devices)
        case let .servers(ports): showServers(ports)
        }
    }

    private mutating func showProcessor(_ busy: Double, after previous: CardContent?) {
        let percent = Self.percent(busy)
        var history: [Int] = []
        if case let .chart(values) = previous?.graphic {
            history = values
        }
        value = "\(percent)%"
        shortValue = value
        detail = switch condition {
        case .hot: "Running hot"
        case .veryHot: "Running very hot"
        case .offline, nil: "In use"
        }
        figures = [percent]
        tolerance = .points(5)
        graphic = .chart(Array((history + [percent]).suffix(Self.historyLength)))
    }

    private mutating func showMemory(used: UInt64, total: UInt64) {
        value = Self.size(used, style: .memory)
        detail = "of \(Self.size(total, style: .memory))"
        let percent = Self.percent(used, of: total)
        shortValue = "\(percent)%"
        figures = [percent]
        tolerance = .points(2)
        graphic = .gauge(percent)
    }

    private mutating func showNetwork(down: Double, up: Double, after previous: CardContent?) {
        let isOffline = condition == .offline
        value = isOffline ? "Offline" : "↓ \(Self.speed(down))"
        detail = isOffline ? "" : "↑ \(Self.speed(up))"
        shortValue = value
        speeds = Array(((previous?.speeds ?? []) + [Self.kilobytes(down + up)]).suffix(Self.historyLength))
        figures = [Self.kilobytes(down), Self.kilobytes(up)]
        tolerance = .speed
        let peak = max(speeds.max() ?? 0, Self.smallestPeak)
        graphic = .chart(speeds.map { $0 * 100 / peak })
    }

    private mutating func showBattery(_ level: Double, isCharging: Bool, isPluggedIn: Bool) {
        let percent = Self.percent(level)
        value = "\(percent)%"
        shortValue = value
        detail = isCharging ? "Charging" : isPluggedIn ? "Plugged in" : "On battery"
        graphic = .gauge(percent)
    }

    private mutating func showStorage(free: UInt64, total: UInt64) {
        value = Self.size(free, style: .file)
        shortValue = value
        detail = "free of \(Self.size(total, style: .file))"
        graphic = .gauge(Self.percent(total - min(free, total), of: total))
    }

    private mutating func showDock(_ name: String?, monitors: Int, failing: String?) {
        if let failing {
            value = "No signal"
            shortValue = value
            detail = failing
            graphic = .status(isProblem: true)
            return
        }
        value = monitors == 0 ? name == nil ? "No dock" : "Connected" : monitors == 1 ? "1 monitor" : "\(monitors) monitors"
        shortValue = monitors == 0 && name == nil ? "–" : "\(monitors)"
        detail = name ?? (monitors == 0 ? "" : "No dock")
        graphic = .status(isProblem: false)
    }

    private mutating func showAudio(_ output: String?, volume: Double?, isMuted: Bool) {
        guard let output else {
            value = "No output"
            shortValue = "–"
            detail = ""
            graphic = .status(isProblem: false)
            return
        }
        let percent = volume.map(Self.percent)
        value = isMuted ? "Muted" : percent.map { "\($0)%" } ?? "Fixed volume"
        shortValue = isMuted ? value : percent.map { "\($0)%" } ?? "Fixed"
        detail = output
        graphic = isMuted ? .gauge(0) : percent.map { .gauge($0) } ?? .status(isProblem: false)
    }

    private mutating func showDevices(_ devices: [DeviceBattery]) {
        let lowest = DeviceBattery.lowest(devices)
        value = lowest.map { "\($0.part.percent)%" } ?? "No devices"
        shortValue = lowest == nil ? "–" : value
        detail = lowest.map { $0.device.name(of: $0.part) } ?? ""
        graphic = lowest.map { .gauge($0.part.percent) } ?? .status(isProblem: false)
        symbol = lowest?.device.kind.symbol
    }

    private mutating func showServers(_ ports: [UInt16]) {
        value = ports.isEmpty ? "No servers" : ports.count == 1 ? "1 server" : "\(ports.count) servers"
        shortValue = "\(ports.count)"
        detail = ports.map { "\($0)" }.joined(separator: ", ")
        graphic = .status(isProblem: false)
    }

    func isWorthDrawing(after drawn: CardContent) -> Bool {
        guard needsAttention == drawn.needsAttention, condition == drawn.condition, figures.count == drawn.figures.count, !figures.isEmpty else { return true }
        return zip(figures, drawn.figures).contains { new, old in
            switch tolerance {
            case .none: true
            case let .points(points): abs(new - old) >= points
            case .speed: abs(new - old) >= max(50, old / 4)
            }
        }
    }

    static func percent(_ fraction: Double) -> Int {
        guard fraction.isFinite else { return 0 }
        return Int((min(max(fraction, 0), 1) * 100).rounded())
    }

    private static func percent(_ part: UInt64, of total: UInt64) -> Int {
        total == 0 ? 0 : percent(Double(part) / Double(total))
    }

    /// Steps of 10 KB/s: a Mac is never fully quiet, and smaller ones would redraw the card for nothing.
    private static func kilobytes(_ bytes: Double) -> Int {
        guard bytes.isFinite, bytes > 0 else { return 0 }
        return Int((bytes / 10000).rounded()) * 10
    }

    static func speed(_ bytes: Double) -> String {
        let kilobytes = kilobytes(bytes)
        guard kilobytes >= 1000 else { return "\(kilobytes) KB/s" }
        let megabytes = Double(kilobytes) / 1000
        return "\(megabytes.formatted(.number.precision(.fractionLength(megabytes < 9.95 ? 1 : 0)).grouping(.never))) MB/s"
    }

    /// Three digits, as in 56.5 GB: more would not fit and would redraw the card for changes nobody can use.
    static func size(_ bytes: UInt64, style: ByteCountFormatStyle.Style) -> String {
        let base: Double = style == .memory ? 1024 : 1000
        var amount = Double(bytes)
        var unit = 1.0
        while amount >= base {
            amount /= base
            unit *= base
        }
        let step: Double = amount >= 100 ? 1 : amount >= 10 ? 10 : 100
        return Int64((amount * step).rounded() / step * unit).formatted(.byteCount(style: style))
    }
}
