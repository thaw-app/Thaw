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

/// An app overflow switched off draws nothing, so other apps are switched off to make room while it is photographed.
/// Overflow's own set is put back exactly; the saved order is never touched.
extension MenuBarItemImageCache {
    @MainActor
    func visibleItemsMissingPictures() -> [MenuBarItem] {
        guard let appState else { return [] }
        let controller = appState.menuBarManager.sectionController
        return MenuBarSection.Name.allCases.flatMap { appState.itemManager.itemCache[$0] }.filter {
            controller.authoredSection(for: $0.uniqueIdentifier) == .visible && !$0.isControlItem
                && !$0.tag.isSystemItem && !$0.tag.isTransientIndicator && image(for: $0.tag) == nil
        }
    }

    /// Listed or not: an item folded behind the arrow is missing from the inventory, yet Layout shows its tile.
    @MainActor
    func visibleKeysMissingPictures() -> Set<String> {
        guard let appState else { return [] }
        let pictured = picturedIdentifiers()
        let running = RunningApplications.shared.current.bundleIdentifiers
        let retired = appState.itemManager.retiredItemNames
        let saved = (appState.menuBarManager.sectionController.sectionItemOrder[.visible] ?? []).map(MenuBarItemTag.canonicalPersistentIdentifier).filter { !retired.contains($0) }
        let absent = Self.savedKeysMissingPictures(saved: saved, pictured: pictured, running: running)
        return Set(visibleItemsMissingPictures().map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) }).union(absent)
            .subtracting(appState.itemManager.editPictureRun.failed)
    }

    nonisolated static func savedKeysMissingPictures(saved: [String], pictured: Set<String>, running: Set<String>) -> [String] {
        saved.map(MenuBarItemTag.canonicalPersistentIdentifier).filter { key in
            let app = FoldedAbsentees.namespace(of: key)
            return !pictured.contains(key) && FoldedAbsentees.isMovable(namespace: app) && running.contains(app)
                && LayoutAbsentItems.standIn(for: key).map { !$0.tag.isTransientIndicator } == true
        }
    }

    @MainActor
    var editNeedsPictures: Bool {
        !visibleKeysMissingPictures().isEmpty || hiddenItemsNeedPictures
    }

    /// Holds overflow still itself until its set is back, so leaving Edit meanwhile runs no pass on the room-making set.
    @MainActor
    func captureMissingPicturesForEditing() async {
        guard let appState, ConcealedPrewarmGate.mayReveal(for: appState) else { return }
        let manager = appState.itemManager
        // An edit that ended before the run began wants no pictures.
        guard manager.overflowArrangingHold.isHeld else { return }
        manager.holdOverflowWhileArranging()
        defer { manager.releaseOverflowAfterArranging() }
        let controller = appState.menuBarManager.sectionController
        let targetKeys = visibleKeysMissingPictures()
        let targetApps = Set(targetKeys.map(FoldedAbsentees.namespace(of:)))
        let overflowSet = controller.overflowHiddenIdentifiers
        let roomAtStart = manager.overflowRevealRoom.added
        let passAtStart = manager.lastOverflowRebalance
        var lastWritten = overflowSet
        defer {
            if !EditPictureTargets.keepsNewerChoice(passAtStart: passAtStart, passNow: manager.lastOverflowRebalance, lastWritten: lastWritten, current: controller.overflowHiddenIdentifiers) {
                manager.setOverflowHidden(EditPictureTargets.restored(overflowSet, roomAtStart: roomAtStart, roomNow: manager.overflowRevealRoom.added), controller: controller)
            }
        }
        if !targetKeys.isEmpty {
            // An app opened from the Thaw Bar before stands left of Thaw's icon, and is switched on here to stay a while.
            await manager.seatAppsOutForNowBackAndSettle()
            let items = MenuBarSection.Name.allCases.flatMap { manager.itemCache[$0] }
            // Switching off one that shares a target's switch would take the target with it.
            let companions = Set(targetKeys.compactMap(LayoutAbsentItems.standIn(for:)).flatMap {
                SharedSwitchReveals.companions(of: $0, among: items, appPath: manager.host.appPath)
            }.map(\.tag.namespace))
            let roomMakers = items.filter { item in
                controller.authoredSection(for: item.uniqueIdentifier) == .visible && !item.isControlItem
                    && !item.tag.isSystemItem && !item.tag.isTransientIndicator && !companions.contains(item.tag.namespace)
                    && !targetApps.contains(FoldedAbsentees.namespace(of: MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier)))
            }
            manager.setOverflowHidden(Set(roomMakers.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) }), controller: controller)
            lastWritten = controller.overflowHiddenIdentifiers
            let attempts = await photographWhenDrawn(targetKeys, switchedOffApps: Set(overflowSet.map(FoldedAbsentees.namespace)), appState: appState)
            Self.diagLog.info(
                "Edit pictures: \(targetKeys.count) Visible target(s) \(targetKeys.sorted()), room made by switching off \(roomMakers.count); per attempt \(attempts)"
            )
        }
        if EditPictureTargets.isStillWanted(holders: manager.overflowArrangingHold.holders) {
            _ = await concealedPrewarm().captureHiddenItems(retakingAll: false)
        }
        saveToDisk()
    }

    @MainActor
    private func photographWhenDrawn(_ targetKeys: Set<String>, switchedOffApps: Set<String>, appState: AppState) async -> [String] {
        var attempts = [String]()
        var tally = EditPictureTargets.Tally()
        var ranToEnd = true
        // MenuBarAgent can take several seconds to draw an app it had switched off.
        for _ in 1 ... EditPictureTargets.Tally.longestRun {
            try? await Task.sleep(for: .milliseconds(700))
            guard EditPictureTargets.isStillWanted(holders: appState.itemManager.overflowArrangingHold.holders) else {
                ranToEnd = false
                break
            }
            let notes = EditPictureTargets.Notes()
            let attempt = await photographDrawnTargets(targetKeys, appState: appState, notes: notes)
            attempts.append(attempt.line)
            tally.note(notes.reading, targets: targetKeys, pictured: picturedIdentifiers())
            // A target its app no longer offers, or one that cannot be read, would keep the other apps off to the end.
            if attempt.isComplete || tally.waiting(targets: targetKeys, pictured: picturedIdentifiers()).isEmpty {
                ranToEnd = false
                break
            }
        }
        let failed = tally.failed(targets: targetKeys, pictured: picturedIdentifiers(), ranToEnd: ranToEnd, switchedOffApps: switchedOffApps)
        appState.itemManager.editPictureRun.noteFailed(failed, undrawn: tally.undrawn(failed))
        return attempts
    }

    /// An app goes on listing its items at old seats while none is drawn, so only the drawn bar decides.
    /// With `replacing`, targets that have a picture get a new one and the caller saves.
    @MainActor
    func photographDrawnTargets(
        _ targetKeys: Set<String>, appState: AppState, replacing: Bool = false, known: [MenuBarItem] = [], notes: EditPictureTargets.Notes? = nil
    ) async -> (line: String, captured: Int, isComplete: Bool, wasDrawn: Bool) {
        let manager = appState.itemManager
        let controller = appState.menuBarManager.sectionController
        guard let displayID = manager.itemDisplayID else { return ("no display", 0, false, false) }
        let live = await MenuBarItem.getMenuBarItems(on: displayID, freshOnly: true)
        let targets = live.filter { targetKeys.contains(MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier)) && (replacing || image(for: $0.tag) == nil) }
        let reader = LiveMenuBarCaptureReader(
            geometryOwners: Self.captureGeometryOwners(for: targets, knownItems: manager.managedItems, recentItems: manager.onScreenItemSnapshot.items)
        )
        guard let bar = await reader.drawnBarOnDisplay(CGDisplayBounds(displayID)) else {
            return ("drawn bar unreadable or mid-change", 0, false, false)
        }
        let reading = Self.reading(of: live, in: bar)
        notes?.reading = reading
        manager.editPictureRun.noteDrawn(apps: reading.drawnApps)
        // Out of sight, as in full screen, the bar is drawn but the apps list nothing.
        let isOutOfSight = targets.isEmpty && replacing && MenuBarPresence.barFrame(on: displayID) == nil
        let drawn = isOutOfSight ? hiddenBarTargets(targetKeys, known: known, drawn: bar, appState: appState) : targets.filter { !Self.drawnEntries(of: $0, in: bar).isEmpty }
        guard !drawn.isEmpty else {
            let line = "drawn 0/\(targets.count): MenuBarAgent draws none of their apps; they report \(targets.map { "\($0.tag.title)@\(Int($0.bounds.minX))w\(Int($0.bounds.width))" })"
            return (line, 0, false, false)
        }
        let drawnKeys = Set(drawn.flatMap { [$0.uniqueIdentifier, MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier)] })
        let admission = CapturePublicationPolicy.admit(layout: manager.layoutPublication, displayID: displayID)
        let pass = await captureImages(
            of: drawn,
            appState: appState,
            options: AXBoundsCropper.Options(
                freshBounds: !isOutOfSight,
                concealedIdentifiers: controller.effectivelyConcealedIdentifiers.subtracting(drawnKeys),
                // A target that kept failing while it was not drawn gets a fresh try now that it is.
                forgivenTags: Set(drawn.map(\.tag)),
                seatsOnDrawnBar: !isOutOfSight
            ),
            geometryOwners: reader.geometryOwners,
            // The app's menus are out of sight with the bar, and end left of everything drawn on it.
            menuEdge: isOutOfSight ? drawn.map(\.bounds.minX).min().map { $0 - 1 } : nil
        )
        let committed = commitRecapturePassSavingConcealed(pass, admission: admission, ignoreRecentMove: true, appState: appState)
        if committed, !replacing {
            saveToDisk()
        }
        let seats = pass.unreadable.isEmpty ? DrawnSeats() : await reader.drawnSeats(for: pass.unreadable.map { ($0, $0.bounds) }, displayID: displayID)
        let line = "drawn \(drawn.count)/\(targets.count) captured \(pass.captured.count) unreadable \(pass.unreadable.count) committed \(committed)"
            + Self.unreadableReasons(pass, seats: seats, bar: bar)
        let isComplete = targetKeys.allSatisfy { key in live.contains { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) == key && image(for: $0.tag) != nil } }
        return (line, committed ? pass.captured.count : 0, isComplete, !pass.captured.isEmpty)
    }

    private static func reading(of live: [MenuBarItem], in bar: [MenuBarAgentWindow.Entry]) -> EditPictureTargets.Reading {
        let byApp = Dictionary(grouping: live) { FoldedAbsentees.namespace(of: MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier)) }
        let drawn = byApp.mapValues { items in items.map { drawnEntries(of: $0, in: bar).count }.max() ?? 0 }
        return EditPictureTargets.Reading(
            listed: Set(live.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) }),
            drawnApps: Set(drawn.filter { $0.value > 0 }.keys),
            fullyDrawnApps: Set(drawn.filter { $0.value > 0 && $0.value >= (byApp[$0.key]?.count ?? 0) }.keys),
            arrowUp: bar.contains(where: \.isOverflowIndicator)
        )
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
