//
//  ExtraVisibilityChannel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Hides Thaw's extra and module bundles itself: Control Center's app list may have no record of
/// them, and native hiding never switches off a bundle under Thaw's own identifier.
///
/// The file holds one entry a line: a bundle identifier hides everything the bundle shows, and
/// "<bundle identifier>:<item>" hides one item. Only the Widgets module takes the second kind.
/// Must match ExtraVisibilityChannel in ThawExtraHelper and WidgetVisibility in the Widgets module.
@MainActor
enum ExtraVisibilityChannel {
    private static let log = DiagLog(category: "SystemExtraStandIn")
    private static var lastHidden: Set<String>?
    /// What native hiding asked for last, or nil before it asked for anything.
    private static var requested: Set<String>?

    static func ownsBundle(_ bundleID: String) -> Bool {
        let own = ThawMenuBarIdentity.bundleIdentifier
        return bundleID.hasPrefix("\(own).extra.") || bundleID.hasPrefix("\(own).module.")
    }

    /// Bundles native hiding must not switch off in the system's Menu Bar list: the extras, which are
    /// hidden through this channel, and Thaw itself, which would lose its icon and both dividers.
    static func keepsOffSystemList(_ bundleID: String) -> Bool {
        bundleID == ThawMenuBarIdentity.bundleIdentifier || ownsBundle(bundleID)
    }

    /// Where Thaw leaves what its helpers read. Must match ExtraVisibilityChannel.folder in ThawExtraHelper.
    nonisolated static var folder: URL {
        URL.applicationSupportDirectory.appending(path: ThawMenuBarIdentity.bundleIdentifier).appending(path: "StandIns")
    }

    static var file: URL {
        file(in: folder)
    }

    static func file(in folder: URL) -> URL {
        folder.appending(path: "hidden-extras.txt")
    }

    static var notification: Notification.Name {
        Notification.Name("\(ThawMenuBarIdentity.bundleIdentifier).extra.visibility")
    }

    static func hide(_ bundleIDs: Set<String>) {
        requested = bundleIDs
        publish(bundleIDs)
    }

    /// Lists the module's items anew, for a change native hiding isn't asked about.
    static func itemsChanged() {
        if let requested {
            publish(requested)
        }
    }

    private static func publish(_ bundleIDs: Set<String>) {
        let items = ModuleItemHiding.current
        hide(
            entries(bundles: bundleIDs, hiddenItems: items?.hiddenItems ?? [], revealedItems: items?.revealedItems ?? []),
            folder: folder,
            announce: announceChange
        )
    }

    /// What to list. A bundle that hides whole needs no items beside it, unless one of them is shown for a while.
    static func entries(bundles: Set<String>, hiddenItems: Set<String>, revealedItems: Set<String>) -> Set<String> {
        func bundle(of item: String) -> String {
            String(item.prefix { $0 != ":" })
        }
        let whole = bundles.subtracting(revealedItems.map(bundle))
        // A name from an imported layout could hold a line break, and with it an entry of its own.
        let items = hiddenItems.filter { !whole.contains(bundle(of: $0)) && !$0.contains(where: \.isNewline) }
        return whole.union(items)
    }

    /// The folder and the announcement are parameters so tests write to a scratch folder and post nothing.
    static func hide(_ requested: Set<String>, folder: URL, announce: () -> Void) {
        let bundleIDs = requested.filter(ownsBundle)
        guard bundleIDs != lastHidden else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try bundleIDs.sorted().joined(separator: "\n").write(to: file(in: folder), atomically: true, encoding: .utf8)
        } catch {
            log.error("could not write hidden extras: \(error.localizedDescription)")
            return
        }
        lastHidden = bundleIDs
        announce()
        log.info("hidden extras: \(bundleIDs.sorted())")
    }

    /// The Time Machine helper reads this flag on launch and on visibility changes.
    static func watchBackupStarts(_ enabled: Bool) {
        watchBackupStarts(enabled, folder: folder, announce: announceChange)
    }

    static func watchBackupStarts(_ enabled: Bool, folder: URL, announce: () -> Void) {
        let flag = folder.appending(path: "watch-backup-starts")
        guard FileManager.default.fileExists(atPath: flag.path) != enabled else { return }
        do {
            if enabled {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Data().write(to: flag, options: .atomic)
            } else {
                try FileManager.default.removeItem(at: flag)
            }
            announce()
        } catch {
            log.error("Could not update the Time Machine trigger: \(error.localizedDescription)")
        }
    }

    private static func announceChange() {
        DistributedNotificationCenter.default().postNotificationName(
            notification,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }
}
