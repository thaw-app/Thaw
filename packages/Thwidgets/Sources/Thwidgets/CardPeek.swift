//
//  CardPeek.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// The part of a reading whose change is worth a look.
enum PeekState: Equatable {
    case sound(output: String?, percent: Int?, isMuted: Bool)
    case charger(isConnected: Bool)
    case connection(isOffline: Bool)
    case lowBatteries(Set<String>)

    init?(_ sample: CardSample, condition: CardCondition?) {
        switch sample {
        case let .audio(output, volume, isMuted): self = .sound(output: output, percent: volume.map(CardContent.percent), isMuted: isMuted)
        case let .battery(_, isCharging, isPluggedIn): self = .charger(isConnected: isCharging || isPluggedIn)
        case .network: self = .connection(isOffline: condition == .offline)
        case let .devices(devices): self = .lowBatteries(DeviceBattery.low(devices))
        case .cpu, .memory, .storage, .dock, .servers: return nil
        }
    }

    /// A battery that is no longer low is no news.
    func isNews(after old: PeekState) -> Bool {
        if case let .lowBatteries(low) = self, case let .lowBatteries(before) = old {
            return !low.isSubset(of: before)
        }
        return self != old
    }
}

extension Card {
    /// How long a change has to last. The network comes and goes for a moment as the Mac wakes up.
    var peekDelay: Duration {
        self == .network ? alertDelay(.offline) : .zero
    }

    /// How long a card that was shown stays away. The sound is changed by hand, and each time is meant.
    var peekPause: Duration {
        switch self {
        case .audio: .zero
        case .devices: .seconds(600)
        case .cpu, .memory, .network, .battery, .storage, .dock, .ports: .seconds(10)
        }
    }
}

/// Decides which card shows itself for a moment. It says when it wants to be asked again.
struct CardPeek {
    static let length = Duration.seconds(3)

    private(set) var shown: Card?
    private(set) var deadline: ContinuousClock.Instant?
    private var waiting: [Card] = []
    /// What a person was last shown, or found when the readings began. A change during the pause is measured against it,
    /// so it is told late, or not at all when it went back.
    private var known: [Card: PeekState] = [:]
    private var latest: [Card: (state: PeekState, since: ContinuousClock.Instant)] = [:]
    private var pausedUntil: [Card: ContinuousClock.Instant] = [:]

    mutating func update(_ card: Card, _ state: PeekState, now: ContinuousClock.Instant) {
        let since = latest[card].flatMap { $0.state == state ? $0.since : nil } ?? now
        latest[card] = (state, since)
        guard now - since >= card.peekDelay else { return }
        guard let old = known[card], state.isNews(after: old) else {
            known[card] = state
            return
        }
        if shown != card, let pause = pausedUntil[card], now < pause { return }
        known[card] = state
        pausedUntil[card] = now + card.peekPause
        if shown == nil || shown == card {
            show(card, now)
        } else if !waiting.contains(card) {
            waiting.append(card)
        }
    }

    mutating func advance(now: ContinuousClock.Instant) {
        guard let deadline, now >= deadline else { return }
        show(waiting.isEmpty ? nil : waiting.removeFirst(), now)
    }

    /// Something else took its place, so what is known stays known.
    mutating func dismiss() {
        shown = nil
        deadline = nil
        waiting = []
    }

    mutating func forget(_ card: Card, now: ContinuousClock.Instant) {
        known[card] = nil
        latest[card] = nil
        pausedUntil[card] = nil
        waiting.removeAll { $0 == card }
        if shown == card {
            deadline = now
        }
    }

    private mutating func show(_ card: Card?, _ now: ContinuousClock.Instant) {
        shown = card
        deadline = card == nil ? nil : now + Self.length
    }
}
