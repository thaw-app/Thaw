//
//  CardAttention.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension Card {
    /// What a hidden card asks to be shown for. The reason its item waits for comes first, and otherwise only what is
    /// a problem counts: a server that runs or a muted Mac is no reason to undo a choice to hide the card.
    func attentionReason(chosen: CardAlertReason?) -> CardAlertReason? {
        switch self {
        case .cpu: chosen ?? .heat
        case .network: chosen ?? .offline
        case .memory, .battery, .storage, .dock, .devices: chosen ?? .usual
        case .audio, .ports: chosen
        }
    }
}

/// Decides when a hidden card asks to be shown and when it lets go. It asks once for each problem, for a few minutes
/// at most, and then keeps quiet for a while, so a value near its limit can't move the menu bar around.
struct CardAttention {
    static let longest = Duration.seconds(5 * 60)
    static let rest = Duration.seconds(10 * 60)

    let reason: CardAlertReason
    private(set) var isAsking = false
    private var alert = CardAlert()
    private var askedAt: ContinuousClock.Instant?
    /// Whether the person was told of the problem, by a request or by the card itself before it was hidden.
    private var isKnown = false

    init(reason: CardAlertReason) {
        self.reason = reason
    }

    mutating func update(isNeeded: Bool, isHidden: Bool, delay: Duration, now: ContinuousClock.Instant) {
        alert.update(isNeeded: isNeeded, delay: delay, now: now)
        guard alert.isShown else {
            isAsking = false
            isKnown = false
            return
        }
        if isAsking {
            isAsking = askedAt.map { now - $0 < Self.longest } ?? false
        } else if !isHidden {
            isKnown = true
        } else if !isKnown, askedAt.map({ now - $0 >= Self.rest }) ?? true {
            isAsking = true
            isKnown = true
            askedAt = now
        }
    }

    /// When something changes without a new reading, for a card that has none coming soon.
    func changesAt(delay: Duration) -> ContinuousClock.Instant? {
        guard alert.isShown else { return alert.comesAt(delay: delay) }
        let limit = isAsking ? askedAt.map { $0 + Self.longest } : isKnown ? nil : askedAt.map { $0 + Self.rest }
        return [alert.goesAt, limit].compactMap(\.self).min()
    }
}
