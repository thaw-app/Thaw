//
//  PunktoModel+Order.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Reordering the apps in the panel's lists. The Visible list is the bar's order; the Hidden list
/// is the order the apps come back in, which macOS forgets while they're hidden, so Punkto keeps it.
extension PunktoModel {
    /// Whether a row can be hidden. An app always can. One of Apple's own items can under Full
    /// hiding, unless macOS keeps it on the bar.
    func canChoose(_ id: String) -> Bool {
        guard id.hasPrefix(PunktoInventory.systemPrefix) else { return true }
        return hidingMethod == .full && !apps.contains { $0.bundleID == id && $0.isLocked }
    }

    /// Why a row in Visible can't be hidden, in Thaw's words, or nil when it can.
    func lockReason(for id: String) -> String? {
        guard !canChoose(id) else { return nil }
        return hidingMethod == .full
            ? String(localized: "macOS keeps this item shown, so it can’t be hidden.", bundle: .module)
            : String(localized: "Native hiding can’t hide macOS’s own items.", bundle: .module)
    }

    /// A drop on a row: the apps go in that row's list, before it. False when none of them can go there.
    @discardableResult
    func drop(_ ids: [String], onto target: HideableApp, hiding: Bool) -> Bool {
        move(ids, beside: target.bundleID, after: false, hiding: hiding)
    }

    /// A drop on a list away from its rows: the apps go to the end of that list. False when none of them can go there.
    @discardableResult
    func dropAtEnd(_ ids: [String], hiding: Bool) -> Bool {
        move(ids, beside: nil, after: false, hiding: hiding)
    }

    /// The context menu's Move Up and Move Down.
    func nudge(_ app: HideableApp, by step: Int) {
        let list = (isHidden(app) ? hiddenApps : visibleApps).map(\.bundleID)
        guard let index = list.firstIndex(of: app.bundleID), list.indices.contains(index + step) else { return }
        move([app.bundleID], beside: list[index + step], after: step > 0, hiding: isHidden(app))
    }

    @discardableResult
    private func move(_ allIDs: [String], beside target: String?, after: Bool, hiding: Bool) -> Bool {
        // A drop can carry any text, so only the panel's own rows move. A locked row can be
        // ordered but not hidden.
        let rows = Set(apps.map(\.bundleID))
        let ids = allIDs.filter { rows.contains($0) && !(hiding && !canChoose($0)) }
        guard !ids.isEmpty else { return false }
        let changesHiding = !ids.allSatisfy { hidden.contains($0) == hiding }
        if changesHiding {
            setHidden(hiding, for: ids)
        }
        let list = (hiding ? hiddenApps : visibleApps).map(\.bundleID)
        let order = PunktoOrder.moved(ids, beside: target, after: after, in: list)
        guard changesHiding || order != list else { return false }
        // Without the order file a reorder can't reach the bar, so the lists keep the bar's order.
        guard order == list || environment.canReorder() else {
            reorderNeedsAccess = true
            return changesHiding
        }
        if !hiding {
            let byID = Dictionary(apps.map { ($0.bundleID, $0) }, uniquingKeysWith: { first, _ in first })
            apps = order.compactMap { byID[$0] } + apps.filter { !order.contains($0.bundleID) }
        }
        // Chosen apps that aren't running aren't listed, but keep their place for when they open.
        let hiddenRows = hiding ? order : hiddenApps.map(\.bundleID)
        hiddenOrder = PunktoOrder.spliced(hiddenRows, into: hiddenOrder, keeping: hidden.contains)
        environment.saveOrder(visibleApps.map(\.bundleID), hiddenOrder, ids)
        return true
    }
}
