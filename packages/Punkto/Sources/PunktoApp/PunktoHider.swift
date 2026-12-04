//
//  PunktoHider.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// What Punkto asks the kit to hide. The calls into the kit are in PunktoHider+Live.swift.
extension PunktoHider {
    /// The bundle an item belongs to: the one that created it, else the one that owns its window.
    /// MenuBarAgent hosts other apps' items too, so its namespace doesn't name their app.
    nonisolated static func bundleID(of item: MenuBarItem) -> String? {
        let namespace = item.tag.namespace == .menuBarAgent ? nil : item.tag.namespace.bundleIdentifier
        return namespace
            ?? item.sourceApplication?.bundleIdentifier
            ?? item.owningApplication?.bundleIdentifier
    }

    /// Whether MenuBarAgent draws the item for another app: its title names none of Apple's modules.
    nonisolated static func isAgentDrawnForApp(_ item: MenuBarItem) -> Bool {
        item.tag.namespace == .menuBarAgent && SystemMenuBarModuleCatalog.moduleName(matching: item.tag.title) == nil
    }

    /// What an item is chosen by in the panel: its app's bundle ID, or for one of Apple's own items
    /// the id of its own row.
    nonisolated static func choiceID(
        of item: MenuBarItem,
        isOwn: (String) -> Bool,
        systemKey: (MenuBarItem) -> String? = { _ in nil },
        bundleID: (MenuBarItem) -> String? = bundleID(of:)
    ) -> String? {
        if PunktoInventory.isSystemRow(item, isOwn: isOwn) {
            return PunktoInventory.systemPrefix + (systemKey(item) ?? item.canonicalIdentifier)
        }
        return bundleID(item)
    }

    /// Whether Full hiding can put the item in the hidden section. As in Thaw, the method that holds
    /// the restriction hides Clock, Control Center and Siri too.
    nonisolated static func canHide(_ item: MenuBarItem) -> Bool {
        item.canBeHidden(experimentalSystemItemHiding: true)
    }

    /// Whether hiding the item's app hides the item. The model keeps an item MenuBarAgent draws for
    /// another app visible, as it does MenuBarAgent's own, but macOS hides it with the app behind it.
    nonisolated static func hidesWithApp(
        _ item: MenuBarItem,
        bundleID: (MenuBarItem) -> String? = bundleID(of:)
    ) -> Bool {
        if canHide(item) { return true }
        guard item.sectionManagementPolicy.isForcedVisible, !item.tag.isLiveActivityPill, isAgentDrawnForApp(item),
              let bundleID = bundleID(item)
        else { return false }
        return !SharedConstants.isAppleBundleIdentifier(bundleID)
    }

    /// The chosen apps whose every read item is one MenuBarAgent draws for them. The kit won't put
    /// such an item in a section, so the read bar's controller can't hide these apps; the standalone
    /// session hides them by bundle ID instead.
    nonisolated static func appsHiddenByBundle(
        hiding bundleIDs: Set<String>,
        items: [MenuBarItem],
        bundleID: (MenuBarItem) -> String? = bundleID(of:)
    ) -> Set<String> {
        var drawn = Set<String>()
        var assignable = Set<String>()
        for item in items where hidesWithApp(item, bundleID: bundleID) {
            guard let app = bundleID(item), bundleIDs.contains(app) else { continue }
            if canHide(item) {
                assignable.insert(app)
            } else {
                drawn.insert(app)
            }
        }
        return drawn.subtracting(assignable)
    }

    /// The chosen apps that are running whose items the last read didn't have.
    nonisolated static func awaitingItems(
        _ running: Set<String>,
        items: [MenuBarItem],
        bundleID: (MenuBarItem) -> String? = bundleID(of:)
    ) -> Set<String> {
        running.subtracting(items.filter { hidesWithApp($0, bundleID: bundleID) }.compactMap(bundleID))
    }

    /// Looks at the bar after each wait while chosen apps are awaited, and assigns when a look has
    /// the items of one of them. A look that finds nothing new changes nothing on the bar. It ends
    /// when no app is awaited, when `read` can't read any more, or after the last wait.
    static func awaitItems(
        waits: [Duration],
        sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        awaited: () -> Set<String>,
        read: () async -> Bool,
        assign: () -> Void
    ) async {
        var awaiting = awaited()
        for wait in waits where !awaiting.isEmpty {
            do { try await sleep(wait) } catch { return }
            guard await read() else { return }
            let still = awaited()
            if !awaiting.isSubset(of: still) { assign() }
            awaiting = still
        }
    }

    /// Every item of a chosen app goes to the hidden section, and every other item stays visible.
    /// macOS hides by app, so the items of one app always travel together. With `choiceID(of:)` as
    /// `bundleID`, Apple's own items that are chosen go too.
    nonisolated static func assignment(
        hiding bundleIDs: Set<String>,
        items: [MenuBarItem],
        bundleID: (MenuBarItem) -> String? = bundleID(of:)
    ) -> [String: MenuBarSectionName] {
        var assignment = [String: MenuBarSectionName]()
        for item in items where canHide(item) {
            let hidden = bundleID(item).map(bundleIDs.contains) ?? false
            assignment[item.uniqueIdentifier] = hidden ? .hidden : .visible
        }
        return assignment
    }

    /// The same, for when the menu bar can't be read: the kit conceals identifiers, each owned
    /// by a bundle, so every app gets one stand-in identifier.
    nonisolated static func input(
        hiding bundleIDs: Set<String>
    ) -> (assignment: [String: MenuBarSectionName], owners: [String: String]) {
        var assignment = [String: MenuBarSectionName]()
        var owners = [String: String]()
        for bundleID in bundleIDs {
            let identifier = standInIdentifier(for: bundleID)
            assignment[identifier] = .hidden
            owners[identifier] = bundleID
        }
        return (assignment, owners)
    }

    /// The identifier input(hiding:) conceals an app under. No item on the bar has it.
    nonisolated static func standInIdentifier(for bundleID: String) -> String {
        "punkto:\(bundleID)"
    }

    nonisolated static func isStandIn(_ identifier: String) -> Bool {
        identifier.hasPrefix("punkto:")
    }
}
