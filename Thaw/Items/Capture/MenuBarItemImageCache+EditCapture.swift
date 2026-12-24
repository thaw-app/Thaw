//
//  MenuBarItemImageCache+EditCapture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXCore
import ThawAXProvider

extension MenuBarItemImageCache {
    /// An app goes on listing its items at old seats while none is drawn, so only the drawn bar decides.
    /// With `replacing`, targets that have a picture get a new one and the caller saves.
    @MainActor
    func photographDrawnTargets(_ targetKeys: Set<String>, appState: AppState) async -> (line: String, captured: Int, isComplete: Bool) {
        let manager = appState.itemManager
        let controller = appState.menuBarManager.sectionController
        guard let displayID = manager.itemDisplayID else { return ("no display", 0, false) }
        let live = await MenuBarItem.getMenuBarItems(on: displayID, freshOnly: true)
        let targets = live.filter { targetKeys.contains(MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier)) && image(for: $0.tag) == nil }
        let reader = LiveMenuBarCaptureReader(
            geometryOwners: Self.captureGeometryOwners(for: targets, knownItems: manager.managedItems, recentItems: manager.onScreenItemSnapshot.items)
        )
        guard let bar = await reader.drawnBarOnDisplay(CGDisplayBounds(displayID)) else {
            return ("drawn bar unreadable or mid-change", 0, false)
        }
        let drawn = targets.filter { !Self.drawnEntries(of: $0, in: bar).isEmpty }
        guard !drawn.isEmpty else {
            let line = "drawn 0/\(targets.count): MenuBarAgent draws none of their apps; they report \(targets.map { "\($0.tag.title)@\(Int($0.bounds.minX))w\(Int($0.bounds.width))" })"
            return (line, 0, false)
        }
        let drawnKeys = Set(drawn.flatMap { [$0.uniqueIdentifier, MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier)] })
        let admission = CapturePublicationPolicy.admit(layout: manager.layoutPublication, displayID: displayID)
        let pass = await captureImages(
            of: drawn,
            appState: appState,
            freshBounds: true,
            concealedIdentifiers: controller.effectivelyConcealedIdentifiers.subtracting(drawnKeys),
            // A target that kept failing while it was not drawn gets a fresh try now that it is.
            forgivenTags: Set(drawn.map(\.tag)),
            geometryOwners: reader.geometryOwners,
            seatsOnDrawnBar: true
        )
        let committed = commitRecapturePassSavingConcealed(pass, admission: admission, ignoreRecentMove: true, appState: appState)
        if committed {
            saveToDisk()
        }
        let seats = pass.unreadable.isEmpty ? DrawnSeats() : await reader.drawnSeats(for: pass.unreadable.map { ($0, $0.bounds) }, displayID: displayID)
        let line = "drawn \(drawn.count)/\(targets.count) captured \(pass.captured.count) unreadable \(pass.unreadable.count) committed \(committed)"
            + Self.unreadableReasons(pass, seats: seats, bar: bar)
        let isComplete = targetKeys.allSatisfy { key in live.contains { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) == key && image(for: $0.tag) != nil } }
        return (line, committed ? pass.captured.count : 0, isComplete)
    }

    @MainActor
    func picturedIdentifiers() -> Set<String> {
        Set(capturesByTag.filter { !$0.value.isEffectivelyBlank }.keys.map { MenuBarItemTag.canonicalPersistentIdentifier($0.tagIdentifier) })
    }

    private static func drawnEntries(of item: MenuBarItem, in bar: [MenuBarAgentWindow.Entry]) -> [MenuBarAgentWindow.Entry] {
        guard let app = DrawnItemFrame.appPID(ownerPID: item.ownerPID, sourcePID: item.sourcePID) else { return [] }
        return bar.filter { $0.ownerPID == app && !$0.isOverflowIndicator }
    }

    private static func unreadableReasons(_ pass: CapturePass, seats: DrawnSeats, bar: [MenuBarAgentWindow.Entry]) -> String {
        guard !pass.unreadable.isEmpty else { return "" }
        let reasons = pass.unreadable.map { item in
            let reason = if seats.occupied.contains(item.uniqueIdentifier) {
                "its seat holds another app's item and its app's drawn items do not pair off with what it lists"
            } else if pass.failedCaptureItems.contains(where: { $0.tag == item.tag }) {
                "the crop failed"
            } else if pass.invalidatedTags.contains(item.tag) {
                "blank, cut off or outside the captured bar"
            } else {
                "skipped, concealed, or moved while capturing"
            }
            let drawn = drawnEntries(of: item, in: bar).map { "\(Int($0.frame.minX))w\(Int($0.frame.width))" }
            return "\(item.tag.title)@\(Int(item.bounds.minX))w\(Int(item.bounds.width)) seat \(seats.moved[item.uniqueIdentifier].map { "\(Int($0.minX))" } ?? "reported") app drawn \(drawn): \(reason)"
        }
        return " " + reasons.joined(separator: "; ")
    }
}
