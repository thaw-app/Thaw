//
//  SectionHidingOrder.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Keeps the parts of a section that Thaw hides itself in step with the apps macOS hides.
///
/// macOS moves everything that changes at the same moment as one. An item or divider of Thaw's that goes earlier
/// makes the fading icons jump over it, and one that comes earlier or later slides while the rest fade in. So they
/// change right after the app list is written, also when the kit holds that change back to space out its writes.
@MainActor
final class SectionHidingOrder {
    struct Environment {
        /// Hides these of Thaw's own bundles and shows the rest.
        var hideOwned: @MainActor (Set<String>) -> Void
        /// Draws the dividers as the sections are now.
        var updateDividers: @MainActor () -> Void = { /* Nothing until the app sets it. */ }
        var now: @MainActor () -> ContinuousClock.Instant = { .now }
        var sleep: @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    }

    /// The kit's shortest gap between two changes to the app list, and some room for the held one to go out.
    static let longestHold: Duration = .milliseconds(750 + 150)

    var environment: Environment

    /// True while the dividers keep their width, whatever the sections say.
    private(set) var holdsDividers = false

    private var ownedToHide: Set<String>?
    private var lastDelivery: ContinuousClock.Instant?
    private var release: Task<Void, Never>?

    init(environment: Environment) {
        self.environment = environment
    }

    deinit {
        release?.cancel()
    }

    /// The kit is changing the app list now; owned are the bundles of Thaw's own to hide with it.
    func deliver(_ owned: Set<String>) {
        let isFirst = lastDelivery == nil
        lastDelivery = environment.now()
        ownedToHide = owned
        // The kit writes the app list after this returns; follow or the next turn, whichever comes first, does the rest.
        if isFirst { hideRemaining() } else { releaseDividers(after: .zero) }
    }

    /// Hides or shows what is still waiting, now. The dividers are the caller's to update.
    func finish() {
        release?.cancel()
        hideRemaining()
        holdsDividers = false
    }

    /// Runs a change to which section is revealed. Without a delivery soon after the last one, the kit is holding it.
    func follow(_ change: () -> Void) {
        let previous = lastDelivery
        change()
        guard previous == lastDelivery else { return finish() }
        guard let previous else { return }
        let left = Self.longestHold - (environment.now() - previous)
        guard left > .zero else { return }
        hideRemaining()
        releaseDividers(after: left)
    }

    private func releaseDividers(after delay: Duration) {
        holdsDividers = true
        release?.cancel()
        release = Task { [weak self, sleep = environment.sleep] in
            try? await sleep(delay)
            guard let self, !Task.isCancelled else { return }
            hideRemaining()
            holdsDividers = false
            environment.updateDividers()
        }
    }

    private func hideRemaining() {
        guard let owned = ownedToHide else { return }
        ownedToHide = nil
        environment.hideOwned(owned)
    }
}

extension SectionHidingOrder {
    /// Follows the sections of this menu bar.
    func attach(to menuBarManager: MenuBarManager) {
        environment.updateDividers = { [weak menuBarManager] in menuBarManager?.updateControlItemStates() }
    }
}
