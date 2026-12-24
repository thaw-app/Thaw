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

        private var notOffered = [String: Int]()
        private var unreadable = [String: Int]()
        private var appDrawnSince = [String: ContinuousClock.Instant]()
        private var latest: ContinuousClock.Instant?

        /// With the arrow up a missing item may be folded, so only an arrow that is down says its app dropped it.
        /// Both counts are of looks in a row, so an item that shows up late starts over.
        mutating func note(_ reading: Reading?, targets: Set<String>, pictured: Set<String>, at now: ContinuousClock.Instant = .now) {
            latest = now
            // Out of sight the bar is drawn while the apps list nothing.
            guard let reading, !reading.listed.isEmpty else { return }
            for key in targets.subtracting(pictured) {
                let app = FoldedAbsentees.namespace(of: key)
                guard reading.drawnApps.contains(app) else { continue }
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

        /// Reached a limit after its app had the time to draw and list everything.
        private func settled(_ missing: Set<String>) -> Set<String> {
            guard let latest else { return [] }
            return missing.filter { key in
                guard let since = appDrawnSince[key], latest - since >= Self.settleTime else { return false }
                return notOffered[key, default: 0] >= Self.notOfferedLimit || unreadable[key, default: 0] >= Self.unreadableLimit
            }
        }

        func waiting(targets: Set<String>, pictured: Set<String>) -> Set<String> {
            let missing = targets.subtracting(pictured)
            return missing.subtracting(settled(missing))
        }
    }
}
