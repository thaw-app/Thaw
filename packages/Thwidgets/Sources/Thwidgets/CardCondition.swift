//
//  CardCondition.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Network
import Synchronization

/// Something unusual about the Mac that a card tells along with its reading.
public enum CardCondition: Sendable {
    case offline
    case hot
    case veryHot

    init?(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .serious: self = .hot
        case .critical: self = .veryHot
        default: return nil
        }
    }
}

/// Keeps the heat macOS last announced. Starts with the first card that asks.
final class HeatWatcher: Sendable {
    static let shared = HeatWatcher()

    private let state = Mutex<CardCondition?>(nil)
    private let announcements = Broadcast<CardCondition?>()

    var condition: CardCondition? {
        state.withLock(\.self)
    }

    func changes() -> AsyncStream<CardCondition?> {
        announcements.stream()
    }

    private init() {
        // Nothing is announced before the state has been asked for once.
        update()
        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: nil) { [weak self] _ in
            self?.update()
        }
    }

    private func update() {
        let condition = CardCondition(ProcessInfo.processInfo.thermalState)
        state.withLock { $0 = condition }
        announcements.send(condition)
    }
}

/// Keeps the connection the system last announced. Starts with the first card that asks.
final class NetworkWatcher: Sendable {
    static let shared = NetworkWatcher()

    private struct State {
        var isOffline = false
        var interfaces: [String] = []
    }

    private let state = Mutex(State())
    private let monitor = NWPathMonitor()
    /// Whether the Mac is offline.
    private let announcements = Broadcast<Bool>()

    var isOffline: Bool {
        state.withLock(\.isOffline)
    }

    /// The Mac's own connections in use, the preferred one first. A VPN's isn't one of them.
    var interfaces: [String] {
        state.withLock(\.interfaces)
    }

    func changes() -> AsyncStream<Bool> {
        announcements.stream()
    }

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let interfaces = path.availableInterfaces.filter { [.wifi, .wiredEthernet, .cellular].contains($0.type) }.map(\.name)
            let isOffline = path.status == .unsatisfied
            self?.state.withLock { $0 = State(isOffline: isOffline, interfaces: interfaces) }
            self?.announcements.send(isOffline)
        }
        monitor.start(queue: DispatchQueue(label: "org.thaw.cards.network", qos: .utility))
    }
}
