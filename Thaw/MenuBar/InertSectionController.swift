//
//  InertSectionController.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// A section controller that never acts on the menu bar: its writes do nothing.
@MainActor
protocol ReadOnlySectionControlling: MenuBarSectionControlling {}

extension ReadOnlySectionControlling {
    func beginClockActivationBridge(scope _: ClockActivationBridgeScope) -> Bool {
        false
    }

    func endClockActivationBridge() { /* Only the running section engine acts. */ }

    func setOverflowHiddenIdentifiers(_: Set<String>) -> Bool {
        false
    }

    func setOverflowHiddenItems(_: [MenuBarItem]) -> Bool {
        false
    }

    func resetAssignment(to _: [String: MenuBarSectionName]) { /* Only the running section engine acts. */ }

    func applyProfileLayout(itemSectionMap _: [String: String], itemOrder _: [String: [String]]) { /* Only the running section engine acts. */ }

    func show(_: MenuBarSectionName, reconcileBoundary _: Bool, synchronizeOrder _: Bool) { /* Only the running section engine acts. */ }

    func hideRevealedSections() { /* Only the running section engine acts. */ }

    func revealItemTemporarily(_: String) { /* Only the running section engine acts. */ }

    func scheduleTemporaryItemConceal(_: String) { /* Only the running section engine acts. */ }

    func setSectionOrder(_: [String], for _: MenuBarSectionName) { /* Only the running section engine acts. */ }

    func setSectionOrder(from _: [MenuBarItem], for _: MenuBarSectionName) { /* Only the running section engine acts. */ }

    var shouldBridgeClockActivation: Bool {
        false
    }

    func setSection(_: MenuBarSectionName, identifier _: String) { /* Only the running section engine acts. */ }

    func setSection(_: MenuBarSectionName, item _: MenuBarItem) { /* Only the running section engine acts. */ }

    func concealTemporarilyRevealedItem(_: String) { /* Only the running section engine acts. */ }

    func concealItemTemporarily(_: String) { /* Only the running section engine acts. */ }

    func revealTransientlyConcealedItem(_: String) { /* Only the running section engine acts. */ }

    func regatherGroups() { /* Only the running section engine acts. */ }

    func pulseRestrictionAfterReflow(liveItems _: [MenuBarItem]) -> Bool {
        false
    }

    func notePreferredPositionsSelfWrite() { /* Only the running section engine acts. */ }

    func refreshHidingAvailability() -> Bool {
        false
    }

    func refresh(forceRestrictionPulse _: Bool, forceReapply _: Bool) { /* Only the running section engine acts. */ }

    func repairGroupInvariantIfNeeded() -> MenuBarItemGroupPolicy.CanonicalizationReport? {
        nil
    }
}

/// A no-op section controller used until performSetup(with:) supplies the
/// real one, so callers never need to check whether a controller exists.
@MainActor
final class InertSectionController: ReadOnlySectionControlling {
    var sectionAssignment: [String: MenuBarSectionName] {
        [:]
    }

    var isOperational: Bool {
        false
    }

    var revealedSection: MenuBarSectionName? {
        nil
    }

    var isHidingAvailable: Bool {
        false
    }

    var isRestrictionApplied: Bool {
        false
    }

    func section(for _: MenuBarItem) -> MenuBarSectionName {
        .visible
    }

    func section(for _: String) -> MenuBarSectionName {
        .visible
    }

    /// With no engine running, nothing is on screen under our control, so a
    /// managed section reads as hidden.
    func isSectionHidden(_: MenuBarSectionName) -> Bool {
        true
    }

    func isNativeOverflowActive(on _: CGDirectDisplayID) -> Bool {
        false
    }

    func nativeOverflowControlBounds(on _: CGDirectDisplayID) -> [CGRect] {
        []
    }

    func displayOrdered(_ items: [MenuBarItem], in _: MenuBarSectionName) -> [MenuBarItem] {
        items
    }

    func ordered(_ items: [MenuBarItem], in _: MenuBarSectionName) -> [MenuBarItem] {
        items
    }

    func authoredSection(for _: String) -> MenuBarSectionName {
        .visible
    }

    func snapshot(for _: String) -> MenuBarItem? {
        nil
    }

    var overflowHiddenIdentifiers: Set<String> {
        []
    }

    var sectionItemOrder: [MenuBarSectionName: [String]] {
        [:]
    }

    var assignedSnapshotTags: Set<MenuBarItemTag> {
        []
    }

    var effectivelyConcealedIdentifiers: Set<String> {
        []
    }
}
