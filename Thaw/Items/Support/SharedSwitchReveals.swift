//
//  SharedSwitchReveals.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Remembers which hidden items were revealed along with another one. Control Center has one switch for an
/// app and the helpers inside it, so Native hiding shows none of them while any of them stays hidden.
@MainActor
final class SharedSwitchReveals {
    static let shared = SharedSwitchReveals()

    /// The kit counts reveals, so each one keeps its own entry until it is handed back.
    private var companions = [String: [[String]]]()
    /// The reveals of a held item, and what each brought along, to hand back when its last holder lets go.
    private var keptForHold = [String: [[String]]]()

    func note(_ identifiers: [String], revealedWith identifier: String) {
        companions[identifier, default: []].append(identifiers)
    }

    /// What the latest reveal of the item brought along.
    func handBack(for identifier: String) -> [String] {
        guard let latest = companions[identifier]?.popLast() else { return [] }
        if companions[identifier]?.isEmpty == true {
            companions[identifier] = nil
        }
        return latest
    }

    func keepForHold(_ identifier: String, companions: [String]) {
        keptForHold[identifier, default: []].append(companions)
    }

    /// One entry for each reveal the hold kept.
    func takeKeptForHold(_ identifier: String) -> [[String]] {
        keptForHold.removeValue(forKey: identifier) ?? []
    }

    /// The candidates of other bundles that live in the same app as the item.
    static func companions(
        of item: MenuBarItem,
        among candidates: [MenuBarItem],
        appPath: (MenuBarItem) -> String?
    ) -> [MenuBarItem] {
        let others = candidates.filter { !sharesNothing($0) && $0.tag.namespace != item.tag.namespace }
        guard !others.isEmpty, !sharesNothing(item), let path = appPath(item) else { return [] }
        return others.filter { appPath($0) == path }
    }

    /// MenuBarAgent draws Apple's items, so they would all count as one app. Thaw's helpers and modules hide their own.
    private static func sharesNothing(_ item: MenuBarItem) -> Bool {
        let isOurs = item.tag.namespace.bundleIdentifier.map { ThawMenuBarIdentity.isFamily($0, of: ThawMenuBarIdentity.bundleIdentifier) } ?? false
        return isOurs || item.isControlItem || item.tag.isSystemItem || item.tag.isThawOwnedNamespace
    }

    static func outermostAppPath(of item: MenuBarItem) -> String? {
        let copies = item.tag.namespace.bundleIdentifier.map { ItemOwnerLookup.runningPIDs(forBundleID: $0) } ?? []
        return NSRunningApplication(processIdentifier: appProcess(of: item.sourcePID ?? item.ownerPID, among: copies))?.bundleURL
            .flatMap(outermostAppPath(containing:))
    }

    /// The item's own process while it runs: of two copies of an app, that one drew the item.
    /// A hidden item can still carry the process its app had before a relaunch, and then any copy stands in.
    nonisolated static func appProcess(of own: pid_t, among copies: [pid_t]) -> pid_t {
        copies.contains(own) ? own : copies.first ?? own
    }

    nonisolated static func outermostAppPath(containing url: URL) -> String? {
        let components = url.standardizedFileURL.pathComponents
        guard let index = components.firstIndex(where: { $0.lowercased().hasSuffix(".app") }) else { return nil }
        return NSString.path(withComponents: Array(components[...index]))
    }
}

extension MenuBarItemManager {
    /// The hidden items Native hiding can only show together with this one.
    func itemsSharingSwitch(with item: MenuBarItem) -> [MenuBarItem] {
        guard host.isNativeHidingActive(), let sectionController else { return [] }
        return SharedSwitchReveals.companions(
            of: item,
            among: itemCache.managedItems.filter { sectionController.section(for: $0) != .visible },
            appPath: host.appPath
        )
    }

    /// The items outside section that have to move there with these, since Native hiding can't split them.
    func switchCompanions(of items: [MenuBarItem], outside section: MenuBarSection.Name) -> [MenuBarItem] {
        guard host.isNativeHidingActive(), let sectionController else { return [] }
        let moving = Set(items.map(\.uniqueIdentifier))
        let candidates = itemCache.managedItems.filter {
            !moving.contains($0.uniqueIdentifier) && sectionController.section(for: $0) != section
        }
        var seen = Set<String>()
        return items.flatMap { SharedSwitchReveals.companions(of: $0, among: candidates, appPath: host.appPath) }
            .filter { seen.insert($0.uniqueIdentifier).inserted }
    }

    /// Reveals one item, and those that share its switch. The UnlessHeld conceals hand them all back.
    func revealTemporarily(_ identifier: String, controller: any MenuBarSectionControlling) {
        let item = itemCache.managedItems.first { $0.uniqueIdentifier == identifier }
        let companions = item.map(itemsSharingSwitch(with:))?.map(\.uniqueIdentifier) ?? []
        controller.revealItemTemporarily(identifier, alongside: companions)
    }

    /// Reveals an item another app holds shown, and those that share its switch, until concealReleasedItem(_:ledger:).
    func revealForHold(_ identifier: String, controller: any MenuBarSectionControlling) {
        revealTemporarily(identifier, controller: controller)
        let ledger = SharedSwitchReveals.shared
        ledger.keepForHold(identifier, companions: ledger.handBack(for: identifier))
    }
}

@MainActor
extension MenuBarSectionControlling {
    func revealItemTemporarily(_ identifier: String, alongside companions: [String], ledger: SharedSwitchReveals = .shared) {
        // The companions go first, so the item's own reveal finds the switch free.
        for companion in companions {
            revealItemTemporarily(companion)
        }
        revealItemTemporarily(identifier)
        ledger.note(companions, revealedWith: identifier)
    }
}
