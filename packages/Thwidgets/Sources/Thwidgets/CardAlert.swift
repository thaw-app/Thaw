//
//  CardAlert.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// What an item that is kept out of the way waits for. Stored as text, so the names stay as they are.
enum CardAlertReason: String {
    /// The card's own limit.
    case usual
    case offline
    case heat
}

extension Card {
    var alertReasons: [CardAlertReason] {
        switch self {
        case .cpu: [.usual, .heat]
        case .network: [.usual, .offline]
        case .memory, .battery, .storage, .dock, .audio, .devices, .ports: [.usual]
        }
    }

    /// When an item that is kept out of the way shows.
    func alertTitle(_ reason: CardAlertReason) -> String {
        switch reason {
        case .usual: usualAlertTitle
        case .offline: "Only when offline"
        case .heat: "Only when the Mac runs hot"
        }
    }

    private var usualAlertTitle: String {
        switch self {
        case .cpu: "Only when above 80%"
        case .memory: "Only when memory runs low"
        case .network: "Only when above 1 MB/s"
        case .battery: "Only at 20% or less"
        case .storage: "Only when less than 10% is free"
        case .dock: "Only when a monitor has no signal"
        case .audio: "Only when the sound is muted"
        case .devices: "Only when a battery is low"
        case .ports: "Only when a server is running"
        }
    }

    /// How long a reason has to last. Opening an app is no reason to move the menu bar around, nor is waking up
    /// a moment before the network does.
    func alertDelay(_ reason: CardAlertReason) -> Duration {
        switch (self, reason) {
        case (_, .heat): .zero
        case (.cpu, _), (.network, _): .seconds(6)
        case (.memory, _), (.battery, _), (.storage, _), (.dock, _), (.audio, _), (.devices, _), (.ports, _): .zero
        }
    }
}

extension CardContent {
    func isNeeded(for reason: CardAlertReason) -> Bool {
        switch reason {
        case .usual: needsAttention
        case .offline: condition == .offline
        case .heat: condition == .hot || condition == .veryHot
        }
    }
}

extension CardSample {
    var needsAttention: Bool {
        switch self {
        case let .cpu(busy): busy > 0.8
        case let .memory(_, _, isLow): isLow
        case let .network(down, up): max(down, up) > 1_000_000
        case let .battery(level, isCharging, isPluggedIn): level <= 0.2 && !isCharging && !isPluggedIn
        case let .storage(free, total): Double(free) < Double(total) * 0.1
        case let .dock(_, _, failing): failing != nil
        case let .audio(_, _, isMuted): isMuted
        case let .devices(devices): !DeviceBattery.low(devices).isEmpty
        case let .servers(ports): !ports.isEmpty
        }
    }
}

/// Decides when an item comes and goes, so a value near its limit doesn't make it blink.
struct CardAlert {
    static let linger = Duration.seconds(30)

    var reason = CardAlertReason.usual
    private(set) var isShown = false
    private var since: ContinuousClock.Instant?
    private var lastNeeded: ContinuousClock.Instant?

    /// When an item that is no longer needed goes, for a card that has no next reading to notice it.
    var goesAt: ContinuousClock.Instant? {
        isShown && since == nil ? lastNeeded.map { $0 + Self.linger } : nil
    }

    /// When an item whose reason has yet to last long enough comes.
    func comesAt(delay: Duration) -> ContinuousClock.Instant? {
        isShown ? nil : since.map { $0 + delay }
    }

    mutating func update(isNeeded: Bool, delay: Duration, now: ContinuousClock.Instant) {
        guard isNeeded else {
            since = nil
            if let lastNeeded, now - lastNeeded >= Self.linger {
                isShown = false
            }
            return
        }
        let start = since ?? now
        since = start
        if isShown || now - start >= delay {
            isShown = true
            lastNeeded = now
        }
    }
}
