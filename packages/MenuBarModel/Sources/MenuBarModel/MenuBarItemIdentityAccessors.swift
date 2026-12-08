//
//  MenuBarItemIdentityAccessors.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

public extension MenuBarItem {
    /// uniqueIdentifier in its canonical form, the key every saved order, assignment and lookup is stored under.
    /// Comparing raw identifiers misses an item whose title changes, such as a clock.
    var canonicalIdentifier: String {
        MenuBarItemTag.canonicalPersistentIdentifier(uniqueIdentifier)
    }
}

public extension MenuBarItem {
    /// Same tag and process, ignoring the volatile window ID (synthetic on
    /// macOS 27). Use it to re-locate an item in a fresh list.
    func hasSameIdentity(as other: MenuBarItem) -> Bool {
        tag.matchesIgnoringWindowID(other.tag) &&
            (sourcePID ?? ownerPID) == (other.sourcePID ?? other.ownerPID)
    }

    /// A looser match than hasSameIdentity(as:): same owning app, ignoring a
    /// possibly-changed transient title (e.g. a Control-Center-style Item-N).
    func hasSameOwner(as other: MenuBarItem) -> Bool {
        tag.namespace == other.tag.namespace &&
            (sourcePID ?? ownerPID) == (other.sourcePID ?? other.ownerPID)
    }
}

public extension MenuBarItemTag.Namespace {
    /// The owning app's bundle identifier, which is what a string namespace holds; nil for the other kinds.
    var bundleIdentifier: String? {
        switch self {
        case let .string(string): string
        case .null, .uuid: nil
        }
    }
}

public extension Bridging {
    /// The display the menu bar is attached to, or the main display when the window server names none.
    static var activeMenuBarDisplayID: CGDirectDisplayID {
        getActiveMenuBarDisplayID() ?? CGMainDisplayID()
    }
}
