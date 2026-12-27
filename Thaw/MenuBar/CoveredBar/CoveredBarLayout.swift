//
//  CoveredBarLayout.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import ThawAXCore

/// In global coordinates with the origin at the top left.
nonisolated struct CoveredBarLayout: Equatable {
    struct Seat: Equatable {
        let ownerPID: pid_t
        let frame: CGRect

        /// The bar is laid out from the right, so an item that got wider still ends where it did.
        func isBack(at now: CGRect) -> Bool {
            abs(now.minX - frame.minX) < 1.5 || abs(now.maxX - frame.maxX) < 1.5
        }
    }

    /// From the lane's leading edge to the last item Thaw may switch off. Nothing right of that moves.
    let region: CGRect
    let seats: [Seat]
    /// On a smaller second display it can be up for good.
    let hadArrow: Bool

    /// Nil when nothing would move, or when macOS's arrow is up and `allowsArrow` is false.
    init?(entries: [MenuBarAgentWindow.Entry], laneLeadingEdge: CGFloat, bar: CGRect, allowsArrow: Bool = false, isMovable: (pid_t) -> Bool) {
        hadArrow = entries.contains(where: \.isOverflowIndicator)
        guard allowsArrow || !hadArrow else { return nil }
        let drawn = entries.filter { $0.frame.minX >= laneLeadingEdge - 1 && $0.frame.width > 0 }
        guard let trailing = drawn.filter({ isMovable($0.ownerPID) }).map(\.frame.maxX).max(), trailing > laneLeadingEdge else { return nil }
        // Whole points: AppKit rounds a window's frame, and a still half a point off looks blurred.
        region = CGRect(x: laneLeadingEdge, y: bar.minY, width: trailing - laneLeadingEdge, height: bar.height).integral
        seats = drawn.map { Seat(ownerPID: $0.ownerPID, frame: $0.frame) }.filter { $0.frame.minX < trailing }
    }

    /// Not by place: a readout that got wider moves everything left of it for good.
    /// `wasShown` is for apps the cover showed, `wasAway` for those that made room.
    func reading(
        of entries: [MenuBarAgentWindow.Entry],
        isMovable: (pid_t) -> Bool,
        isRunning: (pid_t) -> Bool = { _ in true },
        wasShown: (pid_t) -> Bool = { _ in false },
        wasAway: (pid_t) -> Bool = { _ in false }
    ) -> Reading {
        let before = seats.filter { isMovable($0.ownerPID) && $0.frame.width > 4 && isRunning($0.ownerPID) }
            .sorted { $0.frame.minX < $1.frame.minX }.map(\.ownerPID)
        let now = entries.filter { isMovable($0.ownerPID) && $0.frame.width > 4 && $0.frame.minX >= region.minX - 1 }
            .sorted { $0.frame.minX < $1.frame.minX }.map(\.ownerPID)
        let hasArrow = entries.contains(where: \.isOverflowIndicator)
        let had = Dictionary(before.map { ($0, 1) }, uniquingKeysWith: +)
        let has = Dictionary(now.map { ($0, 1) }, uniquingKeysWith: +)
        let kept = had.reduce(0) { $0 + min($1.value, has[$1.key] ?? 0) }
        // Only the owners are known, so the items are in order when those left can be paired up in turn.
        let inOrder = before.count - now.difference(from: before).removals.count
        let isShownStill = has.contains { wasShown($0.key) && $0.value > had[$0.key] ?? 0 }
        let standing: Standing = if isShownStill || inOrder < kept || (kept == 0 && !before.isEmpty) {
            .changing
        } else if hasArrow != hadArrow || had.keys.contains(where: { has[$0] == nil && wasAway($0) }) {
            .waiting
        } else {
            kept < before.count ? .partly : .whole
        }
        return Reading(owners: now, hasArrow: hasArrow, standing: standing)
    }

    struct Reading: Equatable {
        let owners: [pid_t]
        let hasArrow: Bool
        let standing: Standing
    }

    enum Standing: Equatable {
        case whole
        /// The app may have removed items, or they come one by one.
        case partly
        /// An app that made room is still away, or macOS's arrow came or went.
        case waiting
        /// Items are out of order, or one only the cover shows is still there.
        case changing

        /// macOS can take seconds to draw an app it is switching on. Nil when the bar can't stay like this.
        var settle: Duration? {
            switch self {
            case .whole: .zero
            case .partly: .milliseconds(1500)
            case .waiting: .seconds(3)
            case .changing: nil
            }
        }
    }

    /// macOS lays the bar out from the right, so the clicked app stands still once every other item is at its place or left of it.
    /// `isLeaving` tells the apps the cover showed from one that was just launched.
    func isSettled(
        around clicked: Set<pid_t>,
        among entries: [MenuBarAgentWindow.Entry],
        isMovable: (pid_t) -> Bool,
        isRunning: (pid_t) -> Bool = { _ in true },
        isLeaving: (pid_t) -> Bool = { _ in true }
    ) -> Bool {
        let drawn = entries.filter { $0.frame.width > 4 && !$0.isOverflowIndicator }
        guard entries.contains(where: \.isOverflowIndicator) == hadArrow,
              let leading = drawn.filter({ clicked.contains($0.ownerPID) }).map(\.frame.minX).min(),
              let trailing = drawn.filter({ clicked.contains($0.ownerPID) }).map(\.frame.maxX).max()
        else { return false }
        // One that is leaving but still has room right of them lets them slide once it is gone.
        let own = Set(seats.map(\.ownerPID))
        let hasLeaverBeyond = drawn.contains { entry in
            guard entry.frame.minX >= trailing - 2, isMovable(entry.ownerPID), !clicked.contains(entry.ownerPID), !own.contains(entry.ownerPID), isLeaving(entry.ownerPID) else { return false }
            return !drawn.contains { own.contains($0.ownerPID) && $0.frame.insetBy(dx: 1, dy: 0).intersects(entry.frame) }
        }
        guard !hasLeaverBeyond else { return false }
        let others = seats.filter { !clicked.contains($0.ownerPID) && isMovable($0.ownerPID) && $0.frame.width > 4 && isRunning($0.ownerPID) }
        let isBack = { (seat: Seat) in drawn.contains { $0.ownerPID == seat.ownerPID && abs($0.frame.minX - seat.frame.minX) < 1.5 } }
        let isBeyond = { (seat: Seat) in drawn.contains { $0.ownerPID == seat.ownerPID && $0.frame.maxX <= leading + 2 } }
        if others.contains(where: { isBack($0) && $0.frame.minX > leading }), others.allSatisfy({ isBack($0) || isBeyond($0) }) { return true }
        // A readout that got wider moved the rest for good, so all have to be there.
        let rest = reading(of: entries, isMovable: { !clicked.contains($0) && isMovable($0) }, isRunning: isRunning)
        return rest.standing == .whole && !rest.owners.contains { !own.contains($0) && isLeaving($0) }
    }

    /// For a click that has other apps switched off. macOS goes on listing those, which matters only while one is drawn over the clicked app
    /// or has room right of it, since that app slides once it is gone.
    func isUndisturbed(_ clicked: Set<pid_t>, among entries: [MenuBarAgentWindow.Entry], isLeaving: (pid_t) -> Bool) -> Bool {
        let drawn = entries.filter { $0.frame.width > 4 && !$0.isOverflowIndicator }
        let own = drawn.filter { clicked.contains($0.ownerPID) }
        guard let leading = own.map(\.frame.minX).min() else { return false }
        let others = drawn.filter { !clicked.contains($0.ownerPID) }
        let staying = others.filter { !isLeaving($0.ownerPID) }
        func isOver(_ entry: MenuBarAgentWindow.Entry, _ items: [MenuBarAgentWindow.Entry]) -> Bool {
            items.contains { $0.frame.insetBy(dx: 1, dy: 0).intersects(entry.frame) }
        }
        return !others.contains { isLeaving($0.ownerPID) && (isOver($0, own) || ($0.frame.minX > leading && !isOver($0, staying))) }
    }

    /// The Thaw icon and Apple's own, such as a timer. Empty while they can't be told apart for certain.
    func liveSeats(among entries: [MenuBarAgentWindow.Entry], isLive: (pid_t) -> Bool) -> [(seat: CGRect, now: CGRect)] {
        let before = seats.filter { isLive($0.ownerPID) && $0.frame.width > 4 }.sorted { $0.frame.minX < $1.frame.minX }
        let owners = Set(before.map(\.ownerPID))
        return owners.flatMap { owner -> [(seat: CGRect, now: CGRect)] in
            let was = before.filter { $0.ownerPID == owner }.map(\.frame)
            // Those right of the region did not move and are not covered.
            let now = entries.filter { $0.ownerPID == owner && $0.frame.width > 4 && !$0.isOverflowIndicator }.map(\.frame).sorted { $0.minX < $1.minX }.prefix(was.count)
            guard now.count == was.count, zip(was, now).allSatisfy({ abs($0.width - $1.width) < 1.5 }) else { return [] }
            return zip(was, now).map { (seat: $0, now: $1) }
        }
    }

    /// Includes macOS's arrow.
    var itemFrames: [CGRect] {
        seats.map(\.frame).filter { $0.width > 4 }
    }

    func seat(atX x: CGFloat) -> Seat? {
        seats.filter { $0.frame.width > 4 }.first { $0.frame.minX <= x && x < $0.frame.maxX }
    }
}

nonisolated struct CoveredBarReturn {
    private var last: CoveredBarLayout.Reading?
    private var since: SuspendingClock.Instant?

    /// `reading` is nil for a bar that could not be read. Never over at the first look: it takes two alike.
    mutating func isOver(_ reading: CoveredBarLayout.Reading?, at now: SuspendingClock.Instant) -> Bool {
        guard let reading, reading == last, let since else {
            last = reading
            since = now
            return false
        }
        return reading.standing.settle.map { since.duration(to: now) >= $0 } ?? false
    }
}

nonisolated enum CoveredBarTargets {
    struct Item: Equatable {
        let identifier: String
        let app: String
        let changes: Bool
    }

    /// One with several items, such as a system monitor's readouts, or with an item seen changing.
    static func apps(among items: [Item]) -> [String] {
        let counts = Dictionary(grouping: items, by: \.app).mapValues { ($0.count, $0.contains(where: \.changes)) }
        var seen = Set<String>()
        return items.map(\.app).filter { app in
            guard let (count, changes) = counts[app], count > 1 || changes else { return false }
            return seen.insert(app).inserted
        }
    }
}
