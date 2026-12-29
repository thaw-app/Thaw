//
//  CacheSightings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import ThawAXProvider

/// No setting Thaw can read tells an Apple item macOS folded from one switched off.
/// Only an item seen drawn at the latest reading with the arrow down counts as folded.
@MainActor
final class CacheSightings {
    static let shared = CacheSightings()

    /// Thaw clears the arrow within seconds, so an older sighting no longer says what state the item is in.
    static let appleWindow: Duration = .seconds(600)

    /// An app that keeps minting identifiers must not grow it without bound.
    static let lastInCacheCapacity = 500

    /// One complete read can come before an app has listed all it has.
    static let appListedReads = 3
    static let appListedAge: TimeInterval = 5

    /// An app that restarts itself can miss one wait, so one miss does not count.
    static let noShowLimit = 2

    private var appleDrawn = [String: ContinuousClock.Instant]()
    private var lastInCache = [String: Date]()
    /// By bundle namespace: when complete arrow-down reads in a row listed the app, oldest first.
    private var appListed = [String: [Date]]()
    /// When complete reads with the arrow down came, oldest first.
    private var arrowDownReads = [Date]()

    /// How many launches in a row each app let the wait for its item run out.
    private var missedLaunches = [String: Int]()

    /// Nothing before it was seen.
    private(set) var watchingSince: Date?

    /// Pills are skipped: each recording mints a new identifier.
    func recordPublished(_ items: [MenuBarItem], at now: Date = Date()) {
        watchingSince = watchingSince ?? now
        for item in items where !item.tag.isTransientIndicator {
            lastInCache[MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier)] = now
        }
        for bundleID in items.compactMap(\.tag.namespace.bundleIdentifier) {
            missedLaunches[bundleID] = nil
        }
        let excess = lastInCache.count - Self.lastInCacheCapacity
        guard excess > 0 else { return }
        for (identifier, _) in lastInCache.sorted(by: { $0.value < $1.value }).prefix(excess) {
            lastInCache[identifier] = nil
        }
    }

    func recordMissedLaunch(of bundleIDs: Set<String>) {
        for bundleID in bundleIDs {
            missedLaunches[bundleID, default: 0] += 1
        }
    }

    /// Whether the app keeps launching without the item Thaw once saw, so that waiting for it only costs reads.
    func launchesWithoutItem(_ bundleID: String) -> Bool {
        missedLaunches[bundleID, default: 0] >= Self.noShowLimit
    }

    func lastInCache(_ identifier: String) -> Date? {
        lastInCache[MenuBarItemTag.canonicalPersistentIdentifier(identifier)]
    }

    /// Only for a complete read with the arrow down: an app such a read lacks starts over.
    func recordAppsListed(_ items: [MenuBarItem], at now: Date = Date()) {
        arrowDownReads = Self.trimmed(arrowDownReads + [now], at: now)
        let apps = Set(items.map { FoldedAbsentees.namespace(of: MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier)) })
        appListed = appListed.filter { apps.contains($0.key) }
        for app in apps {
            appListed[app] = Self.trimmed((appListed[app] ?? []) + [now], at: now)
        }
    }

    /// Starts at the latest read that is old enough and has enough reads after it, so a burst of reads,
    /// as when Edit switches apps off and on, does not push out the one that already settled the question.
    private static func trimmed(_ reads: [Date], at now: Date) -> [Date] {
        let settled = reads.dropLast(appListedReads - 1).lastIndex { now.timeIntervalSince($0) >= appListedAge }
        return Array(reads[(settled ?? reads.startIndex)...])
    }

    /// The oldest of the app's latest reads in a row, once there are enough of them over a long enough time.
    /// An item last seen before it was in none of them, however long its app has been running.
    func appListedSince(_ namespace: String, now: Date = Date()) -> Date? {
        guard let reads = appListed[namespace], reads.count >= Self.appListedReads, let oldest = reads.first,
              now.timeIntervalSince(oldest) >= Self.appListedAge
        else { return nil }
        return oldest
    }

    /// With the arrow down nothing is folded, so an item those reads lack is not on the bar.
    /// An app opened since the first of them may not have listed all it has.
    func isGone(_ identifier: String, appLaunched: Date?, now: Date = Date()) -> Bool {
        guard arrowDownReads.count >= Self.appListedReads, let oldest = arrowDownReads.first,
              now.timeIntervalSince(oldest) >= Self.appListedAge, appLaunched.map({ $0 < oldest }) ?? true
        else { return false }
        return lastInCache(identifier).map { $0 < oldest } ?? true
    }

    /// Apple's items it lacks are forgotten, since with the arrow down they are switched off.
    func recordArrowDown(_ items: [MenuBarItem], at now: ContinuousClock.Instant = .now) {
        let drawn = Set(items.filter(Self.isDrawnAppleItem).map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) })
        appleDrawn = appleDrawn.filter { drawn.contains($0.key) }
        for identifier in drawn {
            appleDrawn[identifier] = now
        }
    }

    func wasAppleItemDrawnRecently(_ identifier: String, now: ContinuousClock.Instant = .now) -> Bool {
        guard let seen = appleDrawn[MenuBarItemTag.canonicalPersistentIdentifier(identifier)] else { return false }
        return now - seen < Self.appleWindow
    }

    private static func isDrawnAppleItem(_ item: MenuBarItem) -> Bool {
        item.tag.namespace.description.hasPrefix("com.apple.") && item.isOnScreen && item.bounds.width > 0
            && !item.tag.isTransientIndicator && !item.isTransientControlCenterItem
    }
}

extension MenuBarItemManager {
    /// The engine reports the arrow late, so Apple's items count only when it or a fresh read has the arrow down.
    /// A read that changed nothing counts for Forget Item only: Apple's items are judged by the reads that changed something.
    func noteCacheSightings(in cache: ItemCache, sightings: CacheSightings = .shared, unchanged: Bool = false) {
        let now = Date()
        sightings.recordPublished(cache.managedItems, at: now)
        guard let display = cache.displayID ?? itemDisplayID, let controller = sectionController else { return }
        let arrowDown = !isNativeOverflowStillUp(controller, on: display)
        if arrowDown {
            if !unchanged {
                sightings.recordArrowDown(cache.managedItems)
            }
            let read = cacheCycleState.lastRead
            if read.isComplete {
                // A complete read can still carry items it did not see itself.
                let fresh = read.freshCanonicalUIDs
                sightings.recordAppsListed(cache.managedItems.filter { fresh?.contains(MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier)) ?? true }, at: now)
            }
        }
    }
}
