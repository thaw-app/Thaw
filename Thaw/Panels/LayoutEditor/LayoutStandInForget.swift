//
//  LayoutStandInForget.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit

/// A stand-in also draws a live item that is off the bar for now, and forgetting that one would lose its place.
/// So it is offered only for an identifier no cache has shown since its app launched, or in any of its app's latest reads.
@MainActor
enum LayoutStandInForget {
    nonisolated static func isOffered(concealedByOverflow: Bool, lastSeen: Date?, appLaunched: Date?, watchingSince: Date?, appListedSince: Date? = nil) -> Bool {
        guard !concealedByOverflow else { return false }
        // An app that started before Thaw has no launch Thaw watched, so its latest answers without the item have to do.
        if let appListedSince, lastSeen.map({ $0 < appListedSince }) ?? true { return true }
        guard let appLaunched, let watchingSince, watchingSince <= appLaunched else { return false }
        return lastSeen.map { $0 < appLaunched } ?? true
    }

    nonisolated static func isConcealed(_ identifier: String, among concealed: Set<String>) -> Bool {
        let canonical = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        return concealed.contains { MenuBarItemTag.canonicalPersistentIdentifier($0) == canonical }
    }

    static func isOffered(for item: MenuBarItem, appState: AppState, sightings: CacheSightings = .shared) -> Bool {
        if let mirrored = appState.mirroredLayout {
            return mirrored.items.places[item.uniqueIdentifier]?.canBeForgotten == true
        }
        let namespace = FoldedAbsentees.namespace(of: item.uniqueIdentifier)
        let launched = NSRunningApplication.runningApplications(withBundleIdentifier: namespace).compactMap(\.launchDate).max()
        return isOffered(
            concealedByOverflow: isConcealed(item.uniqueIdentifier, among: appState.menuBarManager.sectionController.overflowHiddenIdentifiers),
            lastSeen: sightings.lastInCache(item.uniqueIdentifier),
            appLaunched: launched,
            watchingSince: sightings.watchingSince,
            appListedSince: sightings.appListedSince(namespace)
        )
    }

    static func forget(_ identifier: String, appState: AppState) {
        guard !appState.handsToApp(.forget(identifier)) else { return }
        forget(identifier, controller: appState.menuBarManager.sectionController, undoManager: appState.layoutUndo)
    }

    static func forget(_ identifier: String, controller: any MenuBarSectionControlling, undoManager: UndoManager?) {
        let previous = controller.sectionItemOrder
        (controller as? any ItemForgetting)?.forgetItem(identifier)
        let current = controller.sectionItemOrder
        registerRestore(of: identifier, from: previous.filter { $0.value != current[$0.key] }, controller: controller, undoManager: undoManager)
    }

    /// Undo puts back the one entry, so what was arranged since the item was forgotten stays.
    private static func registerRestore(
        of identifier: String,
        from held: [MenuBarSectionName: [String]],
        controller: any MenuBarSectionControlling,
        undoManager: UndoManager?
    ) {
        guard let undoManager, !held.isEmpty else { return }
        undoManager.registerUndo(withTarget: undoManager) { undoManager in
            let current = controller.sectionItemOrder
            // An item that came back by itself has a place already.
            guard !isConcealed(identifier, among: Set(current.values.joined())) else { return }
            for (section, previous) in held {
                if section != .visible { controller.setSection(section, identifier: identifier) }
                controller.setSectionOrder(restoring(identifier, from: previous, into: current[section] ?? []), for: section)
            }
            undoManager.registerUndo(withTarget: undoManager) { undoManager in
                forget(identifier, controller: controller, undoManager: undoManager)
            }
            undoManager.setActionName(String(localized: "Forget Item"))
        }
        undoManager.setActionName(String(localized: "Forget Item"))
    }

    /// The entry goes back after the neighbor it had before, among the entries that are there now.
    nonisolated static func restoring(_ identifier: String, from previous: [String], into current: [String]) -> [String] {
        let canonical = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        let entries = previous.filter { MenuBarItemTag.canonicalPersistentIdentifier($0) == canonical }
        return IdentifierOrder.reinserting(entries, into: current.filter { !entries.contains($0) }, reference: previous)
    }
}
