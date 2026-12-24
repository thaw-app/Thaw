//
//  QuietItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// Items that took a real click and a press and showed nothing for either. Such an item may switch something without
/// opening anything, and then the press only undoes the click.
/// Kept until Thaw quits: an app that was merely slow gets the press again after that.
@MainActor
final class QuietItems {
    static let shared = QuietItems()

    private var identities = Set<OpenMethodIdentity>()

    func contains(_ identity: OpenMethodIdentity) -> Bool {
        identities.contains(identity)
    }

    /// Nil for a click that was not posted or a press that did not reach the app, which says nothing about the item.
    func note(clickReacted: Bool?, pressReacted: Bool?, for identity: OpenMethodIdentity) {
        if clickReacted == false, pressReacted == false { identities.insert(identity) }
    }
}
