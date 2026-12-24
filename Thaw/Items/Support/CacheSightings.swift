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

    private var appleDrawn = [String: ContinuousClock.Instant]()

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
    func noteCacheSightings(in cache: ItemCache, sightings: CacheSightings = .shared) {
        guard let display = cache.displayID ?? itemDisplayID, let controller = sectionController else { return }
        let arrowDown = !isNativeOverflowStillUp(controller, on: display)
        if arrowDown {
            sightings.recordArrowDown(cache.managedItems)
        }
    }
}
