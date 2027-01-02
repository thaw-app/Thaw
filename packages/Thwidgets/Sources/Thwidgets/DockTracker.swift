//
//  DockTracker.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

struct Dock: Equatable {
    let id: UInt64
    let name: String
    let firmware: String
}

/// A monitor's cable, as the Mac sees it.
struct VideoLink: Equatable {
    let id: String
    let monitor: String?
    let port: String
    let isOnDock: Bool
    /// 0 without a link.
    let lanes: Int
    let rate: String?

    var isUp: Bool {
        lanes > 0
    }

    var name: String {
        monitor ?? "Unknown monitor"
    }

    var route: String {
        isOnDock ? "\(port) through the dock" : "\(port) directly"
    }

    var speed: String {
        (lanes == 1 ? "1 lane" : "\(lanes) lanes") + (rate.map { " at \($0)" } ?? "")
    }
}

struct Display: Equatable {
    let id: String
    let name: String
    let width: Int
    let height: Int
    let hertz: Int

    var mode: String {
        "\(width) x \(height) at \(hertz) Hz"
    }
}

/// One try to set up a monitor's link, from the system's own log.
struct LinkAttempt: Equatable {
    let monitor: String
    let time: UInt64
}

struct DockSnapshot: Equatable {
    var docks: [Dock] = []
    var links: [VideoLink] = []
    var displays: [Display] = []
    var attempts: [LinkAttempt] = []
}

/// Follows the dock and the monitors, and tells one that gets no picture from one that is still connecting.
struct DockTracker {
    static let failureDelay = Duration.seconds(10)
    /// Every link drops and comes back when the displays wake, so nothing counts for a while after a pause.
    static let settleDelay = Duration.seconds(15)
    /// Longer than a hidden card goes between two readings.
    static let longestStep = Duration.seconds(90)

    private(set) var current = DockSnapshot()
    private(set) var recent = RecentEvents()
    private var previous: DockSnapshot?
    private var downSince: [String: ContinuousClock.Instant] = [:]
    private var failing: Set<String> = []
    private var attempts: [String: Int] = [:]
    private var lastAttempt: UInt64 = 0
    private var lastUpdate: ContinuousClock.Instant?
    private var settleUntil: ContinuousClock.Instant?
    private var isResuming = false

    /// For when reading starts again, as after the displays slept.
    mutating func resume() {
        isResuming = true
    }

    @discardableResult
    mutating func update(_ snapshot: DockSnapshot, now: ContinuousClock.Instant, date: Date = .now) -> [String] {
        current = snapshot
        countAttempts(in: snapshot)
        if let lastUpdate, isResuming || now - lastUpdate > Self.longestStep {
            downSince = [:]
            settleUntil = now + Self.settleDelay
        }
        lastUpdate = now
        isResuming = false
        if let settleUntil, now < settleUntil {
            failing.subtract(snapshot.links.filter(\.isUp).map(\.id))
            return []
        }
        settleUntil = nil
        let old = previous ?? DockSnapshot()
        let events = dockEvents(from: old, to: snapshot) + linkEvents(from: old, to: snapshot, now: now) + displayEvents(from: old, to: snapshot)
        previous = snapshot
        recent.add(events, at: date)
        return events
    }

    var sample: CardSample {
        .dock(
            name: current.docks.first?.name,
            monitors: current.links.count(where: \.isUp),
            failing: current.links.first { failing.contains($0.id) && !$0.isUp }?.name
        )
    }

    var report: [CardSection] {
        let docks = current.docks.map { "\($0.name), firmware \($0.firmware)" }
        let links = current.links.flatMap { link in
            ["\(link.name): \(link.isUp ? link.speed : failing.contains(link.id) ? "no video link" : "connecting")", "    \(link.route)"]
        }
        return [
            CardSection(title: "Dock", lines: docks.isEmpty ? ["No dock connected"] : docks),
            CardSection(title: "Video links", lines: links.isEmpty ? ["No monitor detected"] : links),
            CardSection(title: "Displays", lines: current.displays.map { "\($0.name): \($0.mode)" }),
        ] + [recent.section].compactMap(\.self)
    }

    private mutating func countAttempts(in snapshot: DockSnapshot) {
        if previous != nil {
            for attempt in snapshot.attempts where attempt.time > lastAttempt {
                attempts[attempt.monitor, default: 0] += 1
            }
        }
        lastAttempt = max(lastAttempt, snapshot.attempts.map(\.time).max() ?? 0)
    }

    private func dockEvents(from old: DockSnapshot, to new: DockSnapshot) -> [String] {
        let oldIDs = old.docks.map(\.id)
        let newIDs = new.docks.map(\.id)
        return old.docks.filter { !newIDs.contains($0.id) }.map { "\($0.name) disconnected" }
            + new.docks.filter { !oldIDs.contains($0.id) }.map { "\($0.name) connected" }
    }

    private mutating func linkEvents(from old: DockSnapshot, to new: DockSnapshot, now: ContinuousClock.Instant) -> [String] {
        var events: [String] = []
        for link in old.links where !new.links.contains(where: { $0.id == link.id }) {
            events.append("\(link.name) unplugged from \(link.route)")
            downSince[link.id] = nil
            failing.remove(link.id)
            attempts[link.name] = nil
        }
        for link in new.links {
            let last = old.links.first { $0.id == link.id }
            if last == nil {
                events.append("\(link.name) detected on \(link.route)")
            }
            guard !link.isUp else {
                if failing.remove(link.id) != nil {
                    events.append("\(link.name) has a video link again: \(link.speed)")
                } else if last?.lanes != link.lanes || last?.rate != link.rate {
                    events.append("\(link.name) video link: \(link.speed)")
                }
                downSince[link.id] = nil
                attempts[link.name] = nil
                continue
            }
            let since = downSince[link.id] ?? now
            downSince[link.id] = since
            if !failing.contains(link.id), now - since >= Self.failureDelay {
                failing.insert(link.id)
                // The system's log only names the monitor, so with two of the same name the tries could be either's.
                let isOnlyOne = new.links.count(where: { $0.name == link.name }) == 1
                let tries = (isOnlyOne ? attempts[link.name] : nil).map { $0 == 1 ? " after 1 link attempt" : " after \($0) link attempts" } ?? ""
                events.append("\(link.name) has no video link\(tries)")
            }
        }
        return events
    }

    private func displayEvents(from old: DockSnapshot, to new: DockSnapshot) -> [String] {
        var events = old.displays.filter { display in !new.displays.contains { $0.id == display.id } }.map { "\($0.name) went offline" }
        for display in new.displays {
            if let last = old.displays.first(where: { $0.id == display.id }) {
                if last.mode != display.mode {
                    events.append("\(display.name) changed from \(last.mode) to \(display.mode)")
                }
            } else {
                events.append("\(display.name) online: \(display.mode)")
            }
        }
        return events
    }
}
