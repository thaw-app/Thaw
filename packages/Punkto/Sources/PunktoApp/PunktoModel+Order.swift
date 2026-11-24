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
    /// A drop on a row: the apps go in that row's list, before it.
    func drop(_ ids: [String], onto target: HideableApp, hiding: Bool) {
        move(ids, beside: target.bundleID, after: false, hiding: hiding)
    }

    /// A drop on a list away from its rows: the apps go to the end of that list.
    func dropAtEnd(_ ids: [String], hiding: Bool) {
        move(ids, beside: nil, after: false, hiding: hiding)
    }

    /// The context menu's Move Up and Move Down.
    func nudge(_ app: HideableApp, by step: Int) {
        let list = (isHidden(app) ? hiddenApps : visibleApps).map(\.bundleID)
        guard let index = list.firstIndex(of: app.bundleID), list.indices.contains(index + step) else { return }
        move([app.bundleID], beside: list[index + step], after: step > 0, hiding: isHidden(app))
    }

    private func move(_ allIDs: [String], beside target: String?, after: Bool, hiding: Bool) {
        // Apple's items can be ordered but not hidden.
        let ids = hiding ? allIDs.filter { !$0.hasPrefix(PunktoInventory.systemPrefix) } : allIDs
        guard !ids.isEmpty else { return }
        if !ids.allSatisfy({ hidden.contains($0) == hiding }) {
            setHidden(hiding, for: ids)
        }
        if hiding {
            hiddenOrder = PunktoOrder.moved(ids, beside: target, after: after, in: hiddenApps.map(\.bundleID))
        } else {
            let order = PunktoOrder.moved(ids, beside: target, after: after, in: visibleApps.map(\.bundleID))
            let byID = Dictionary(apps.map { ($0.bundleID, $0) }, uniquingKeysWith: { first, _ in first })
            apps = order.compactMap { byID[$0] } + apps.filter { !order.contains($0.bundleID) }
        }
        saveOrder()
    }

    private func saveOrder() {
        environment.saveOrder(visibleApps.map(\.bundleID), hiddenApps.map(\.bundleID))
    }
}
