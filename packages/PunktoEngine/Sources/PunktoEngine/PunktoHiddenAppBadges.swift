//
//  PunktoHiddenAppBadges.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// Thaw's hidden-app badges, for Punkto: the badges hidden apps put on their Dock icons, always on,
/// as in Thaw's Simple Mode. Reads are observable, as Thaw's are.
@MainActor
public final class PunktoHiddenAppBadges {
    private let badges: HiddenAppBadges

    /// - Parameter hiddenBundleIDs: The apps Punkto hides.
    public convenience init(hiddenBundleIDs: @escaping @MainActor () -> Set<String>) {
        self.init(badges: HiddenAppBadges(), hiddenBundleIDs: hiddenBundleIDs)
    }

    init(badges: HiddenAppBadges, hiddenBundleIDs: @escaping @MainActor () -> Set<String>) {
        self.badges = badges
        badges.hiddenBundleIDs = hiddenBundleIDs
        badges.setEnabled(true)
    }

    /// Whether no hidden app shows a badge.
    public var isEmpty: Bool {
        badges.isEmpty
    }

    /// The badge of the hidden app with bundleID.
    public func label(forBundleID bundleID: String) -> String? {
        badges.labels[bundleID]
    }
}
