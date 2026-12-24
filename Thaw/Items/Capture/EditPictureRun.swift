//
//  EditPictureRun.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// A second run would save the first one's room-making set as overflow's own, so every Layout surface joins the one run.
@MainActor
final class EditPictureRun: OverflowPassPart {
    private var task: Task<Void, Never>?
    /// Targets a run gave up on. Trying them again would empty the bar at every Edit.
    private(set) var failed = Set<String>()
    /// The failed ones whose app drew nothing at all, which may only have been slow.
    private var undrawn = Set<String>()

    /// Turning overflow off must not let a second run start beside the first.
    var survivesReset: Bool {
        true
    }

    func join(_ capture: @escaping @MainActor () async -> Void) async {
        if let task {
            return await task.value
        }
        // Never cancelled: every wait in the run is bounded, and it stops by itself once no edit is open.
        let running = Task { @MainActor [weak self] in
            await capture()
            self?.task = nil
        }
        task = running
        await running.value
    }

    func noteFailed(_ targets: Set<String>, undrawn: Set<String> = []) {
        failed.formUnion(targets)
        self.undrawn.formUnion(undrawn.intersection(targets))
    }

    /// What was drawn and still could not be photographed stays failed.
    func noteDrawn(apps: Set<String>) {
        let drawn = undrawn.filter { apps.contains(FoldedAbsentees.namespace(of: $0)) }
        undrawn.subtract(drawn)
        failed.subtract(drawn)
    }
}

extension MenuBarItemManager {
    var editPictureRun: EditPictureRun {
        overflowPassState.part()
    }
}

nonisolated enum EditPictureTargets {
    /// What one look at the drawn bar says, in canonical identifiers and bundle namespaces.
    nonisolated struct Reading: Equatable {
        var listed: Set<String>
        var drawnApps: Set<String>
        /// Apps with as many drawn entries as items they list.
        var fullyDrawnApps: Set<String>
        var arrowUp: Bool
    }

    /// Filled in by a photograph that got as far as reading the drawn bar.
    @MainActor
    final class Notes {
        var reading: Reading?
    }

    /// The run holds one share itself, so any other share is an edit still open.
    static func isStillWanted(holders: Int) -> Bool {
        holders > 1
    }

    /// A pass the hold lets through, as for the overflow switch or a profile, chose a newer set the run must not write over.
    static func keepsNewerChoice(passAtStart: ContinuousClock.Instant?, passNow: ContinuousClock.Instant?, lastWritten: Set<String>, current: Set<String>) -> Bool {
        passAtStart != passNow && lastWritten != current
    }

    /// Reveal room may hand its items back, or take more, while the pictures are taken.
    static func restored(_ saved: Set<String>, roomAtStart: Set<String>, roomNow: Set<String>) -> Set<String> {
        let current = Set(roomNow.map(MenuBarItemTag.canonicalPersistentIdentifier))
        let returned = Set(roomAtStart.map(MenuBarItemTag.canonicalPersistentIdentifier)).subtracting(current)
        return saved.filter { !returned.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }.union(roomNow)
    }

    /// Decides when waiting longer cannot bring a target's picture.
    nonisolated struct Tally {
        static let longestRun = 15
        static let notOfferedLimit = 2
        static let unreadableLimit = 3
        /// An app goes on drawing and listing its items for a while after its first one shows.
        static let settleTime: Duration = .seconds(5)
        /// An app with its icon turned off never draws, however long the others stay off.
        static let undrawnLimit: Duration = .seconds(5)

        private var notOffered = [String: Int]()
        private var unreadable = [String: Int]()
        private var appDrawnSince = [String: ContinuousClock.Instant]()
        private var undrawnSince = [String: ContinuousClock.Instant]()
        private var latest: ContinuousClock.Instant?
        private var hasReadBar = false

        /// With the arrow up a missing item may be folded, so only an arrow that is down says its app dropped it.
        /// Both counts are of looks in a row, so an item that shows up late starts over.
        mutating func note(_ reading: Reading?, targets: Set<String>, pictured: Set<String>, at now: ContinuousClock.Instant = .now) {
            latest = now
            // Out of sight the bar is drawn while the apps list nothing.
            guard let reading, !reading.listed.isEmpty else { return }
            hasReadBar = true
            for key in targets.subtracting(pictured) {
                let app = FoldedAbsentees.namespace(of: key)
                guard reading.drawnApps.contains(app) else {
                    undrawnSince[key] = reading.arrowUp ? nil : undrawnSince[key] ?? now
                    continue
                }
                undrawnSince[key] = nil
                let since = appDrawnSince[key] ?? now
                appDrawnSince[key] = since
                if reading.listed.contains(key) {
                    notOffered[key] = nil
                    // Until the app has drawn all it lists, a listed item may just not be drawn yet.
                    if reading.fullyDrawnApps.contains(app) || now - since >= Self.settleTime {
                        unreadable[key, default: 0] += 1
                    }
                } else {
                    unreadable[key] = nil
                    if !reading.arrowUp {
                        notOffered[key, default: 0] += 1
                    }
                }
            }
        }

        /// Reached a limit after its app had the time to draw and list everything, or drew nothing in that time.
        private func settled(_ missing: Set<String>) -> Set<String> {
            guard let latest else { return [] }
            return missing.filter { key in
                if let since = undrawnSince[key], latest - since >= Self.undrawnLimit { return true }
                guard let since = appDrawnSince[key], latest - since >= Self.settleTime else { return false }
                return notOffered[key, default: 0] >= Self.notOfferedLimit || unreadable[key, default: 0] >= Self.unreadableLimit
            }
        }

        func waiting(targets: Set<String>, pictured: Set<String>) -> Set<String> {
            let missing = targets.subtracting(pictured)
            return missing.subtracting(settled(missing))
        }

        /// A run that ended early says nothing about what it was still waiting for, nor does one that never read the bar.
        /// An app overflow had switched off can take longer to draw than a run waits, so it fails only once it has drawn.
        func failed(targets: Set<String>, pictured: Set<String>, ranToEnd: Bool, switchedOffApps: Set<String> = []) -> Set<String> {
            guard hasReadBar else { return [] }
            let missing = targets.subtracting(pictured)
            let slow = undrawn(missing).filter { switchedOffApps.contains(FoldedAbsentees.namespace(of: $0)) }
            return (ranToEnd ? missing : settled(missing)).subtracting(slow)
        }

        func undrawn(_ targets: Set<String>) -> Set<String> {
            targets.filter { appDrawnSince[$0] == nil }
        }
    }
}
