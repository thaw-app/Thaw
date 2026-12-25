//
//  RetiredItemNames.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// Names a hidden app's item was saved under and no longer uses, so it isn't listed twice.
///
/// Only a placeholder replaced by a real name, or a name that differs in case alone, is retired: any other
/// missing item may be one the app shows only some of the time. The saved section and order are kept.
@MainActor
final class RetiredItemNames {
    /// One read can catch an app before all its items are there.
    static let confirmationInterval = Duration.seconds(2)

    private static let key = "RetiredItemNames"
    private static let leftOutKey = "RetiredItemNames.leftOutCopies"

    private let defaults: UserDefaults
    /// Only names missing from every read since; an app that leaves the bar starts over when it returns.
    private var firstSeenStale = [String: ContinuousClock.Instant]()
    /// The copies left out are kept for the next launch, since their saved entries are.
    var doubledItems: DoubledItems {
        didSet {
            guard doubledItems.leftOut != oldValue.leftOut else { return }
            defaults.set(doubledItems.leftOut.sorted(), forKey: Self.leftOutKey)
        }
    }

    private(set) var retired: Set<String> {
        didSet {
            guard retired != oldValue else { return }
            defaults.set(retired.sorted(), forKey: Self.key)
        }
    }

    init(defaults: UserDefaults = MenuBarEngineDefaults.store) {
        self.defaults = defaults
        retired = Set(defaults.stringArray(forKey: Self.key) ?? [])
        doubledItems = DoubledItems(leftOut: Set(defaults.stringArray(forKey: Self.leftOutKey) ?? []))
    }

    /// Records a read of the bar against the items Thaw lists, and returns the names it retired.
    @discardableResult
    func note(onBar live: [MenuBarItem], listed: [MenuBarItem], now: ContinuousClock.Instant = .now) -> Set<String> {
        let current = Set(live.map(\.canonicalIdentifier))
        retired.subtract(current)

        let itemsByApp = Dictionary(grouping: live.filter { $0.isOnScreen && $0.bounds.width > 0 }, by: \.tag.namespace)
        var confirmed = Set<String>()
        var stillStale = [String: ContinuousClock.Instant]()
        for item in listed where !retired.contains(item.canonicalIdentifier) {
            let identifier = item.canonicalIdentifier
            guard let appItems = itemsByApp[item.tag.namespace],
                  !current.contains(identifier), Self.isOldName(item, of: appItems)
            else { continue }
            let firstSeen = firstSeenStale[identifier] ?? now
            if firstSeen.duration(to: now) >= Self.confirmationInterval {
                confirmed.insert(identifier)
            } else {
                stillStale[identifier] = firstSeen
            }
        }
        firstSeenStale = stillStale
        retired.formUnion(confirmed)
        return confirmed
    }

    private static func isOldName(_ item: MenuBarItem, of appItems: [MenuBarItem]) -> Bool {
        guard !item.isControlItem, !item.tag.isSystemItem, !item.tag.isThawOwnedNamespace,
              item.tag.namespace.bundleIdentifier?.hasPrefix("com.apple.") == false
        else { return false }
        let titles = appItems.map(\.tag.title)
        if MenuBarItemTag.isGenericItemTitle(item.tag.title) {
            return titles.allSatisfy { !$0.isEmpty && !MenuBarItemTag.isGenericItemTitle($0) }
        }
        return titles.contains { $0 != item.tag.title && $0.caseInsensitiveCompare(item.tag.title) == .orderedSame }
    }
}

extension MenuBarItemCache {
    /// Drops hidden items listed under a retired name, unless that is all their app has in the cache.
    func leavingOut(retired: Set<String>) -> Self {
        guard !retired.isEmpty else { return self }
        let namedApps = Set(managedItems.filter { !retired.contains($0.canonicalIdentifier) }.map(\.tag.namespace))
        var cache = self
        for section in [MenuBarSectionName.hidden, .alwaysHidden] {
            cache[section] = cache[section].filter {
                !retired.contains($0.canonicalIdentifier) || !namedApps.contains($0.tag.namespace)
            }
        }
        return cache
    }
}

extension MenuBarItemManager {
    /// With the second copies the lists leave out for now.
    var retiredItemNames: Set<String> {
        cacheCycleState.retiredItemNames.retired
            .union(cacheCycleState.retiredItemNames.doubledItems.leftOut.map(MenuBarItemTag.canonicalPersistentIdentifier))
    }

    /// macOS's overflow can leave one of an app's items off the bar while the others stay, so nothing is read then.
    func noteRetiredNames(onBar live: [MenuBarItem]) {
        guard let displayID = itemDisplayID, sectionController?.isNativeOverflowActive(on: displayID) == false else { return }
        let names = cacheCycleState.retiredItemNames.note(onBar: live, listed: itemCache[.hidden] + itemCache[.alwaysHidden])
        guard !names.isEmpty else { return }
        MenuBarItemManager.diagLog.info("Retired old names of hidden items: \(names.sorted())")
    }
}
