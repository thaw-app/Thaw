//
//  MenuBarItemManager+Persistence.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
import MenuBarModel
import PlatformRuntimeKit
import ThawAXProvider
import ThawLayout

extension MenuBarItemManager {
    /// Lives in the ThawLayout package; the alias keeps MenuBarItemManager.NewItemsPlacement working.
    typealias NewItemsPlacement = ThawLayout.NewItemsPlacement

    func loadKnownItemIdentifiers() {
        let key = "MenuBarItemManager.knownItemIdentifiers"
        let defaults = MenuBarEngineDefaults.store
        if let stored = defaults.array(forKey: key) as? [String] {
            knownItemIdentifiers = Set(stored.map(MenuBarItemTag.canonicalPersistentIdentifier))
        }
    }

    func persistKnownItemIdentifiers() {
        let key = "MenuBarItemManager.knownItemIdentifiers"
        let defaults = MenuBarEngineDefaults.store
        defaults.set(
            Array(Set(knownItemIdentifiers.map(MenuBarItemTag.canonicalPersistentIdentifier))),
            forKey: key
        )
    }

    /// Compares one settled inventory with the apps that hosted items last
    /// session, and publishes the ones still missing.
    func noteUnseenMenuBarHosts(in cache: ItemCache, running: RunningApplicationSnapshot) {
        guard !barSettling.isSettling, !areControlItemsMissing else { return }
        let key = UnseenMenuBarHosts.defaultsKey
        let defaults = MenuBarEngineDefaults.store
        var tracker = unseenHosts
            ?? UnseenMenuBarHosts(expected: defaults.dictionary(forKey: key) as? [String: Int] ?? [:])

        let ourBundleID = Bundle.main.bundleIdentifier ?? ""
        func isTracked(_ bundle: String) -> Bool {
            !SharedConstants.isAppleBundleIdentifier(bundle) && !bundle.hasPrefix(ourBundleID)
        }
        let bundlesByPID = running.bundleIdentifiersByPID
        let seen = Set(cache.managedItems.compactMap { item in
            bundlesByPID[item.sourcePID ?? item.ownerPID]
        }.filter(isTracked))
        // Natively hidden apps publish nothing on purpose.
        let nativelyHidden = host.nativeHiddenBundleIDs()
        let running = Set(bundlesByPID.values.filter(isTracked)).subtracting(nativelyHidden)

        // An app switched off in System Settings, or one that answers with no items, is not being missed.
        let candidates = tracker.candidates(seen: seen, running: running)
        let answeredEmpty = MenuBarItemAXProvider.processesAnsweringWithNoItems()
        let quiet = MenuBarAllowState.switchedOff(among: candidates)
            .union(answeredEmpty.compactMap { bundlesByPID[$0] })

        if tracker.update(seen: seen, running: running, quiet: quiet, now: .now) {
            let flagged = tracker.flagged
            if !flagged.isEmpty {
                MenuBarItemManager.diagLog.warning(
                    "menu bar items expected from running apps are not visible to the walk: \(flagged.sorted())"
                )
            }
            unseenHostBundleIDs = flagged
        }
        unseenHosts = tracker

        let persisted = tracker.persisted()
        if persisted != lastPersistedExpectedHosts {
            defaults.set(persisted, forKey: key)
            lastPersistedExpectedHosts = persisted
        }
    }

    func loadPinnedBundleIDs() {
        let defaults = MenuBarEngineDefaults.store
        if let hidden = defaults.array(forKey: "MenuBarItemManager.pinnedHiddenBundleIDs") as? [String] {
            pinnedHiddenBundleIDs = Set(hidden)
        }
        if let alwaysHidden = defaults.array(forKey: "MenuBarItemManager.pinnedAlwaysHiddenBundleIDs") as? [String] {
            pinnedAlwaysHiddenBundleIDs = Set(alwaysHidden)
        }
    }

    func persistPinnedBundleIDs() {
        let defaults = MenuBarEngineDefaults.store
        defaults.set(Array(pinnedHiddenBundleIDs), forKey: "MenuBarItemManager.pinnedHiddenBundleIDs")
        defaults.set(Array(pinnedAlwaysHiddenBundleIDs), forKey: "MenuBarItemManager.pinnedAlwaysHiddenBundleIDs")
    }

    func loadSavedSectionOrder() {
        if let stored = MenuBarEngineDefaults.store.dictionary(forKey: SavedSectionOrderDefaults.key) as? [String: [String]] {
            savedSectionOrder = Self.canonicalizedSectionOrder(stored)
        }
    }

    func loadNewItemsPlacementPreference() {
        if let data = Defaults.data(forKey: .newItemsPlacementData),
           let stored = try? JSONDecoder().decode(NewItemsPlacement.self, from: data)
        {
            newItemsPlacement = NewItemsPlacement(
                sectionKey: stored.sectionKey,
                anchorIdentifier: stored.anchorIdentifier.map(MenuBarItemTag.canonicalPersistentIdentifier),
                relation: stored.relation
            )
            return
        }

        let storedSection = Defaults.string(forKey: .newItemsSection) ?? ""
        let resolvedSection = sectionName(for: storedSection) ?? .hidden
        newItemsPlacement = NewItemsPlacement(
            sectionKey: sectionKey(for: resolvedSection),
            anchorIdentifier: nil,
            relation: .sectionDefault
        )
    }

    func persistNewItemsPlacementPreference() {
        Defaults.set(newItemsPlacement.sectionKey, forKey: .newItemsSection)
        let placement = NewItemsPlacement(
            sectionKey: newItemsPlacement.sectionKey,
            anchorIdentifier: newItemsPlacement.anchorIdentifier.map(MenuBarItemTag.canonicalPersistentIdentifier),
            relation: newItemsPlacement.relation
        )
        do {
            let data = try JSONEncoder().encode(placement)
            Defaults.set(data, forKey: .newItemsPlacementData)
        } catch {
            // Keep the last placement that encoded rather than clearing a
            // working preference.
            MenuBarItemManager.diagLog.error("Could not encode the New Items placement; keeping the stored one: \(error)")
        }
    }

    func persistSavedSectionOrder() {
        savedSectionOrder = Self.canonicalizedSectionOrder(savedSectionOrder)
        MenuBarEngineDefaults.store.set(savedSectionOrder, forKey: SavedSectionOrderDefaults.key)
    }

    /// Hands a mirror to the controller and adopts its committed order, since it may refuse membership changes.
    /// placedByUser, or a ⌘-drag the last mirror has not seen, makes the bar's order the user's own, so the authored order is not refilled over it.
    func adoptMirroredOrder(
        _ mirrored: [String: [String]],
        controller: (any MenuBarSectionControlling)?,
        placedByUser: Bool = false
    ) {
        let userArranged = placedByUser || savedOrderMirrorGate.mirrorIsBehind(userDragEndedAt: lastUserMenuBarDragEnd, windowed: host.isNativeHidingActive())
        let resolved = userArranged ? mirrored : keepingAuthoredOrder(mirrored)
        if let controller, let recorder = controller as? any ObservedOrderRecording {
            recorder.recordObservedOrder(OrderRecording.observedOrder(from: resolved))
            adoptControllerOrder(from: controller)
            return
        }
        guard resolved != savedSectionOrder else { return }
        savedSectionOrder = resolved
        persistSavedSectionOrder()
        MenuBarItemManager.diagLog.debug(
            "Mirrored macOS 27 section order: \(resolved.mapValues(\.count))"
        )
    }

    /// Native hiding reseats items as it switches apps off and on, so the bar's order is not the user's.
    /// Hidden items are never drawn and are cached by the seats they last had, so every section is kept this way.
    func keepingAuthoredOrder(_ mirrored: [String: [String]]) -> [String: [String]] {
        guard host.isNativeHidingActive() else { return mirrored }
        var kept = mirrored
        for section in MenuBarSection.Name.allCases {
            let key = sectionKey(for: section)
            guard let order = mirrored[key], let saved = savedSectionOrder[key] else { continue }
            kept[key] = OverflowLaneOrder.refilling(order, inOrderOf: saved)
        }
        return kept
    }

    /// Takes the order the controller committed as Thaw's own saved order, so the two agree after it normalized.
    func adoptControllerOrder(from controller: any MenuBarSectionControlling) {
        savedSectionOrder = OrderRecording.savedOrder(from: controller.sectionItemOrder)
        persistSavedSectionOrder()
    }

    /// Applies a profile's layout to the controller, then keeps the order it committed rather than the profile's.
    func commitProfileLayout(
        itemSectionMap: [String: String],
        itemOrder: [String: [String]],
        to controller: any MenuBarSectionControlling
    ) {
        controller.applyProfileLayout(itemSectionMap: itemSectionMap, itemOrder: itemOrder)
        adoptControllerOrder(from: controller)
        // Hidden items take the profile's places, not the ones the last pass knew.
        OverflowSlotReference.noteEdited(controller.sectionItemOrder[.visible] ?? [])
    }

    /// Resets the controller's assignment, then keeps the order it left rather than clearing Thaw's copy.
    /// The controller decides what survives a reset, such as the Visible order.
    func resetControllerAssignment(
        to assignment: [String: MenuBarSectionName],
        controller: any MenuBarSectionControlling
    ) {
        controller.resetAssignment(to: assignment)
        adoptControllerOrder(from: controller)
    }

    private static func canonicalizedSectionOrder(
        _ order: [String: [String]]
    ) -> [String: [String]] {
        order.mapValues(MenuBarItemTag.canonicalPersistentIdentifiers)
    }

    /// Drops only _NS:<number> titles, which AppKit regenerates on every
    /// relaunch, so they never match again.
    ///
    /// Unresolvable owners are kept: helpers may be inner bundles
    /// LaunchServices never indexes, and absence from one walk proves nothing.
    /// Quit apps and non-bundle owners are kept too.
    func pruneSavedSectionOrderGhosts() {
        var removed: [String] = []
        savedSectionOrder = savedSectionOrder.mapValues { identifiers in
            identifiers.filter { identifier in
                guard let title = MenuBarItemTag.persistentIdentifierParts(identifier)?.title else {
                    return true
                }
                if title.contains(/^_NS:\d+$/) {
                    removed.append(identifier)
                    return false
                }
                return true
            }
        }
        guard !removed.isEmpty else { return }
        MenuBarItemManager.diagLog.info(
            "pruneSavedSectionOrderGhosts: removed \(removed.count) unreachable entries: \(removed.joined(separator: ", "))"
        )
        persistSavedSectionOrder()
    }
}
