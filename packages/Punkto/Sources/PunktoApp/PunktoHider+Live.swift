//
//  PunktoHider+Live.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import PunktoEngine
import ThawAXProvider

/// Hides whole apps as Thaw does: every Accessibility-read item of a chosen app goes to the hidden
/// section, which the kit keeps concealed. Without Accessibility it hides on a bundle-to-identifier map.
final class PunktoHider {
    private let session = RuntimeSessionController()
    private let context = PunktoSectionContext()
    private lazy var controller = RuntimeSectionController(context: context)
    private var hiding: Set<String> = []
    private var started = false
    /// Bundle-ID hiding cannot hide Apple's own items. Reapply when full Accessibility returns.
    private(set) var needsAccessibilityReapply = false
    /// The apps the standalone session hides, as last applied. The read bar's controller has its own
    /// session, and the standalone one keeps hiding until told to show.
    private var standaloneHiding: Set<String> = []
    /// Set while the controller's assignment hides something, so losing full Accessibility releases it.
    private var controllerHides = false
    private var refresh: Task<Void, Never>?
    private var settling: Task<Void, Never>?
    private var appWatch: PunktoRunningApps?
    private var observers: [any NSObjectProtocol] = []
    /// Items the Punkto Bar is opening, by identifier, with the app the standalone session shows for each.
    private var opening: [String: String] = [:]

    /// Set while the order engine is on: picks what is assigned (replacing `assignment`), and hears
    /// what was assigned so it can author the hidden section's order.
    var makeAssignment: ((Set<String>, [MenuBarItem]) -> [String: MenuBarSectionName])?
    var didAssign: (([MenuBarItem]) -> Void)?

    /// How long after an app launches or quits the bar is read again, so its items have appeared.
    private static let settleDelay = Duration.seconds(1)
    /// The waits between further reads while a running chosen app has no item yet. Login items can
    /// take a minute, so the last read is as late as Thaw's last look after a launch.
    private static let lateItemDelays: [Duration] = [.seconds(2), .seconds(4), .seconds(13), .seconds(20), .seconds(20), .seconds(30)]
    /// How long after the Punkto Bar opens the bar is read, as long as Thaw waits after its own opens.
    private static let barOpenDelay = Duration.milliseconds(500)

    /// The controller Punkto hides through, for the order engine to be given the same one.
    var sectionController: RuntimeSectionController { controller }

    /// The last read of the bar, and its menu checks, for opening a hidden item.
    var sectionContext: PunktoSectionContext { context }

    var isAvailable: Bool { session.refreshAvailability() }

    /// Hides exactly these apps. An empty set shows everything.
    @discardableResult
    func apply(hiding bundleIDs: Set<String>) -> Bool {
        hiding = bundleIDs
        observeAppsIfNeeded()
        // A Choose Apps grant reads only some apps' items, so it hides by bundle ID like no grant does.
        guard PunktoAccessibility.isGranted else {
            needsAccessibilityReapply = true
            releaseController()
            // Apple's own items are chosen by item, which only a read of the bar can hide.
            return applyStandalone(hiding: bundleIDs.filter { !$0.hasPrefix(PunktoInventory.systemPrefix) })
        }
        // Apps no longer chosen are shown now; the read narrows the rest to those the controller can't hide.
        let kept = standaloneHiding.intersection(bundleIDs)
        if kept != standaloneHiding, !applyStandalone(hiding: kept) {
            return false
        }
        startIfNeeded()
        reapply()
        awaitItemsAfterApplying()
        needsAccessibilityReapply = false
        return true
    }

    /// Hides without reading the bar. The kit builds its allowlist from the apps running now.
    @discardableResult
    private func applyStandalone(hiding bundleIDs: Set<String>) -> Bool {
        let input = Self.input(hiding: bundleIDs)
        let reached = session.applyPersisted(sectionAssignment: input.assignment, knownBundleIDs: input.owners)
        if reached {
            standaloneHiding = bundleIDs
        }
        return reached
    }

    /// Shows everything the controller hides. Without full Accessibility the bar isn't read again, so
    /// the last read's items are all assigned to visible.
    private func releaseController() {
        refresh?.cancel()
        refresh = nil
        guard controllerHides else { return }
        controller.resetAssignment(to: Self.assignment(hiding: [], items: context.items))
        controller.refresh(forceReapply: true)
        controllerHides = false
    }

    /// Waits for the last apply to reach the bar. It reads the bar first, so it ends later.
    func finishApplying() async {
        // A launch or quit can start a newer apply while this waits; wait for that one too.
        var waited: Task<Void, Never>?
        while let current = refresh, current != waited {
            waited = current
            await current.value
        }
    }

    /// Reads the bar and assigns, again, after something about it may have changed.
    func reapply() {
        refresh?.cancel()
        refresh = Task { [weak self] in
            guard let self else { return }
            await context.requestCacheWalk()
            guard !Task.isCancelled else { return }
            assign()
        }
    }

    /// Assigns the items of the last read.
    private func assign() {
        let assignment = makeAssignment?(hiding, context.items)
            ?? Self.assignment(hiding: hiding, items: context.items, bundleID: PunktoInventory.choiceID(of:))
        controller.resetAssignment(to: assignment)
        controllerHides = assignment.values.contains(.hidden)
        didAssign?(context.items)
        controller.refresh(forceReapply: true)
        hideAppsTheControllerCannot()
    }

    private func startIfNeeded() {
        guard !started else { return }
        started = true
        controller.start()
    }

    /// NSWorkspace announces only apps with a Dock icon, so chosen apps without one come from Thaw's
    /// watch. Apps also start while the displays sleep or another user is in, so coming back reads too.
    private func observeAppsIfNeeded() {
        guard appWatch == nil else { return }
        appWatch = PunktoRunningApps { [weak self] launched, terminated in
            guard let self, Self.changesHiding(launched + terminated, hiding: hiding) else { return }
            reapplyAfterSettling()
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reapplyAfterSettling() }
            })
        }
    }

    /// Whether these apps starting or quitting calls for a read: the ones NSWorkspace announces, as
    /// before, and every chosen app.
    private static func changesHiding(_ apps: [NSRunningApplication], hiding: Set<String>) -> Bool {
        apps.contains { $0.activationPolicy == .regular || $0.bundleIdentifier.map(hiding.contains) == true }
    }

    /// The chosen apps that are running with no item on the last read.
    private var appsAwaitingItems: Set<String> {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        return Self.awaitingItems(hiding.intersection(running), items: context.items)
    }

    /// Reads the bar once after a launch, quit or wake settles, then keeps looking for the
    /// items of chosen apps the read didn't have.
    private func reapplyAfterSettling() {
        settling?.cancel()
        settling = Task { [weak self] in
            do {
                try await Task.sleep(for: Self.settleDelay)
            } catch {
                return
            }
            guard let self, hidesWithAccess() else { return }
            guard started else { return }
            reapply()
            await awaitItems()
        }
    }

    /// The same looks after an apply, which reads the bar itself: an app that was slow to answer, or
    /// that adds its item after Punkto starts at login, is otherwise shown and left out of the Punkto Bar.
    private func awaitItemsAfterApplying() {
        settling?.cancel()
        settling = Task { [weak self] in await self?.awaitItems() }
    }

    /// The Punkto Bar's look after it opens. An app the reads missed is hidden once found, and listed
    /// the next time the bar opens: the open bar keeps the list it was given.
    func lookAfterBarOpens() async {
        await awaitItems(waits: [Self.barOpenDelay])
    }

    /// False once Accessibility is gone, after moving the hide to bundle IDs as on any other apply.
    private func hidesWithAccess() -> Bool {
        guard PunktoAccessibility.isGranted else {
            if controllerHides || !standaloneHiding.isEmpty { apply(hiding: hiding) }
            return false
        }
        return true
    }

    private func awaitItems(waits: [Duration] = lateItemDelays) async {
        await finishApplying()
        guard !Task.isCancelled else { return }
        await Self.awaitItems(
            waits: waits,
            awaited: { [weak self] in self?.appsAwaitingItems ?? [] },
            read: { [weak self] in
                guard let self, hidesWithAccess(), started else { return false }
                await context.requestCacheWalk()
                // Losing Accessibility during the walk releases the controller, which assigning would undo.
                return !Task.isCancelled && hidesWithAccess()
            },
            assign: { [weak self] in self?.assign() }
        )
    }
}

// MARK: - Apps the controller can't hide

/// The kit won't assign an item MenuBarAgent draws for an app to a section, so an app with only such
/// items is hidden by bundle ID through the standalone session, alongside the controller.
extension PunktoHider {
    /// Returns false when the hide didn't reach the bar.
    @discardableResult
    private func hideAppsTheControllerCannot() -> Bool {
        let wanted = Self.appsHiddenByBundle(hiding: hiding, items: context.items).subtracting(opening.values)
        return wanted == standaloneHiding || applyStandalone(hiding: wanted)
    }

    /// Shows the app of an item the Punkto Bar opens, when the standalone session hides it. The kit
    /// shows the item for the controller, which doesn't reach this hide.
    func showForOpening(_ identifier: String) {
        guard PunktoAccessibility.isGranted,
              let item = context.items.first(where: { $0.uniqueIdentifier == identifier }),
              let app = Self.bundleID(of: item), standaloneHiding.contains(app)
        else { return }
        opening[identifier] = app
        hideAppsTheControllerCannot()
    }

    /// Hides the app again after an open, if it is still hidden. Called after every reveal.
    func endOpening(_ identifier: String) {
        let wasShown = opening.removeValue(forKey: identifier) != nil
        // Accessibility taken away during the open: the hide moves to bundle IDs, as on any other apply.
        guard PunktoAccessibility.isGranted else {
            if wasShown || controllerHides { apply(hiding: hiding) }
            return
        }
        // A hide that didn't reach the bar leaves the app shown, so it is tried again once things settle.
        if wasShown, !hideAppsTheControllerCannot() {
            reapplyAfterSettling()
        }
    }
}
