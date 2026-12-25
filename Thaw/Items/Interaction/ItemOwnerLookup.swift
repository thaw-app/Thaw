//
//  ItemOwnerLookup.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXCore
import ThawAXProvider

/// The process a click on an item is aimed at.
///
/// The runtime can list a hidden item with no owner (PID 0). Event taps and
/// Accessibility both need a real process, so every way of opening such an
/// item failed. Its identity still names the app's bundle ID.
nonisolated enum ItemOwnerLookup {
    /// The item's own process, or for an item listed without one, the single
    /// running app its bundle ID names; see itemOwners(among:) for two copies.
    static func pid(
        for item: MenuBarItem,
        runningPIDs: (String) -> [pid_t] = { itemOwnerPIDs(forBundleID: $0) }
    ) -> pid_t {
        let pid = item.sourcePID ?? item.ownerPID
        guard pid <= 0, let bundleID = item.tag.namespace.bundleIdentifier else {
            return pid
        }
        let running = runningPIDs(bundleID)
        return running.count == 1 ? running[0] : pid
    }

    /// item with the process pid(for:) finds filled in when it was listed without one. Every check
    /// after a press looks for the item's process: its menu, its drawn entry and the element at its
    /// spot. With PID 0 none of them found anything, so an item that opened counted as a miss.
    static func resolving(
        _ item: MenuBarItem,
        runningPIDs: (String) -> [pid_t] = { itemOwnerPIDs(forBundleID: $0) }
    ) -> MenuBarItem {
        guard (item.sourcePID ?? item.ownerPID) <= 0 else { return item }
        let pid = pid(for: item, runningPIDs: runningPIDs)
        guard pid > 0 else { return item }
        return MenuBarItem(
            tag: item.tag,
            windowID: item.windowID,
            ownerPID: item.ownerPID > 0 ? item.ownerPID : pid,
            sourcePID: pid,
            bounds: item.bounds,
            title: item.title,
            isOnScreen: item.isOnScreen,
            isFoldedBehindNativeOverflow: item.isFoldedBehindNativeOverflow
        )
    }

    /// An app without a bundle ID is found by its exact process name, which its items carry instead.
    static func runningPIDs(
        forBundleID bundleID: String,
        among applications: @autoclosure () -> [NSRunningApplication] = NSWorkspace.shared.runningApplications
    ) -> [pid_t] {
        let copies = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        guard !copies.isEmpty else {
            // The same name can be two different programs, which the rule for copies of one app can't tell apart.
            return applications().filter { $0.bundleIdentifier == nil && $0.localizedName == bundleID }.map(\.processIdentifier)
        }
        return copies.map(\.processIdentifier)
    }

    /// runningPIDs(forBundleID:), with two copies of an app told apart where itemOwners(among:) can.
    /// Asks every copy over Accessibility when there are several, and one that hangs holds the caller up.
    /// A copy that can't be read may be the one with the item, so then all are returned.
    static func itemOwnerPIDs(
        forBundleID bundleID: String,
        copies: (String) -> [NSRunningApplication] = { NSRunningApplication.runningApplications(withBundleIdentifier: $0) },
        menuBarItemCount: (pid_t) -> Int? = { readMenuBarItemCount(pid: $0) }
    ) -> [pid_t] {
        let copies = copies(bundleID)
        guard copies.count > 1 else { return runningPIDs(forBundleID: bundleID) }
        var candidates = [RunningCopy]()
        for copy in copies {
            guard let count = menuBarItemCount(copy.processIdentifier) else {
                return copies.map(\.processIdentifier)
            }
            candidates.append(RunningCopy(
                pid: copy.processIdentifier,
                hasMenuBarItems: count > 0,
                isAccessory: copy.activationPolicy == .accessory
            ))
        }
        return itemOwners(among: candidates)
    }

    /// Nil when the app did not answer, which is not the same as having no items.
    static func readMenuBarItemCount(pid: pid_t) -> Int? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, AXPrimitives.defaultMessagingTimeout)
        let read = AXPrimitives.extrasMenuBarRead(of: app)
        guard let bar = read.bar else {
            return ExtrasBarAbsenceLedger.absence(for: read.result, elapsed: read.elapsed) == nil ? nil : 0
        }
        // Elements read from the app keep the system default timeout, not the app element's.
        AXUIElementSetMessagingTimeout(bar, AXPrimitives.defaultMessagingTimeout)
        var children: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(bar, kAXChildrenAttribute as CFString, &children)
        return menuBarItemCount(result, children: (children as? [AXUIElement])?.count)
    }

    /// A bar that has no children attribute is empty. Any other failure is no answer.
    static func menuBarItemCount(_ result: AXError, children: Int?) -> Int? {
        switch result {
        case .success: children
        case .noValue, .attributeUnsupported: 0
        default: nil
        }
    }

    struct RunningCopy: Equatable {
        let pid: pid_t
        /// False for every copy while Native hiding has the app switched off.
        let hasMenuBarItems: Bool
        let isAccessory: Bool
    }

    /// An app can run a second copy of itself, for its settings, beside the menu bar one.
    /// Copies this can't tell apart are all returned.
    static func itemOwners(among copies: [RunningCopy]) -> [pid_t] {
        for rule in [\RunningCopy.hasMenuBarItems, \.isAccessory] {
            let matches = copies.filter { $0[keyPath: rule] }
            if matches.count == 1 { return [matches[0].pid] }
        }
        return copies.map(\.pid)
    }
}
