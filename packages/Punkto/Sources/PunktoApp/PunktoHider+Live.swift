//
//  PunktoHider+Live.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import ThawAXProvider

/// Hides whole apps as Thaw does: every Accessibility-read item of a chosen app goes to the hidden
/// section, which the kit keeps concealed. Without Accessibility it hides on a bundle-to-identifier map.
final class PunktoHider {
    private let session = RuntimeSessionController()
    private let context = PunktoSectionContext()
    private lazy var controller = RuntimeSectionController(context: context)
    private var hiding: Set<String> = []
    private var started = false
    /// The apps the standalone session hides, as last applied. The read bar's controller has its own
    /// session, and the standalone one keeps hiding until told to show.
    private var standaloneHiding: Set<String> = []
    /// Set while the controller's assignment hides something, so losing full Accessibility releases it.
    private var controllerHides = false
    private var refresh: Task<Void, Never>?
    private var settling: Task<Void, Never>?
    /// Chosen apps that launched and had no item on the last read yet.
    private var awaitingItems: Set<String> = []
    private var observers: [any NSObjectProtocol] = []
    /// Items the Punkto Bar is opening, by identifier, with the app the standalone session shows for each.
    private var opening: [String: String] = [:]

    /// Set while the order engine is on: picks what is assigned (replacing `assignment`), and hears
    /// what was assigned so it can author the hidden section's order.
    var makeAssignment: ((Set<String>, [MenuBarItem]) -> [String: MenuBarSectionName])?
    var didAssign: (([MenuBarItem]) -> Void)?

    /// How long after an app launches or quits the bar is read again, so its items have appeared.
    private static let settleDelay = Duration.seconds(1)
    /// The further reads after a launch while a chosen app has no item yet, as some apps add theirs late.
    private static let lateItemDelays = [Duration.seconds(2), .seconds(4)]

    /// The controller Punkto hides through, for the order engine to be given the same one.
    var sectionController: RuntimeSectionController { controller }

    /// The last read of the bar, and its menu checks, for opening a hidden item.
    var sectionContext: PunktoSectionContext { context }

    var isAvailable: Bool { session.refreshAvailability() }

    /// Hides exactly these apps. An empty set shows everything.
    @discardableResult
    func apply(hiding bundleIDs: Set<String>) -> Bool {
        hiding = bundleIDs
        awaitingItems.formIntersection(bundleIDs)
        observeAppsIfNeeded()
        // A Choose Apps grant reads only some apps' items, so it hides by bundle ID like no grant does.
        guard PunktoAccessibility.isGranted else {
            releaseController()
            return applyStandalone(hiding: bundleIDs)
        }
        // Apps no longer chosen are shown now; the read narrows the rest to those the controller can't hide.
        let kept = standaloneHiding.intersection(bundleIDs)
        if kept != standaloneHiding, !applyStandalone(hiding: kept) {
            return false
        }
        startIfNeeded()
        reapply()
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
            let assignment = makeAssignment?(hiding, context.items) ?? Self.assignment(hiding: hiding, items: context.items)
            controller.resetAssignment(to: assignment)
            controllerHides = assignment.values.contains(.hidden)
            didAssign?(context.items)
            controller.refresh(forceReapply: true)
            hideAppsTheControllerCannot()
        }
    }

    private func startIfNeeded() {
        guard !started else { return }
        started = true
        controller.start()
    }

    /// A launch or quit changes which apps the hide covers, with or without Accessibility.
    private func observeAppsIfNeeded() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            let isLaunch = name == NSWorkspace.didLaunchApplicationNotification
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let launched = isLaunch ? app?.bundleIdentifier : nil
                MainActor.assumeIsolated { self?.reapplyAfterSettling(launched: launched) }
            })
        }
    }

    /// Reads the bar once after a launch or quit settles. While a chosen app that launched has no
    /// item on the read, it reads again a few times, since some apps add their items seconds later.
    private func reapplyAfterSettling(launched: String?) {
        if let launched, hiding.contains(launched) {
            awaitingItems.insert(launched)
        }
        settling?.cancel()
        settling = Task { [weak self] in
            for delay in [Self.settleDelay] + Self.lateItemDelays {
                do {
                    try await Task.sleep(for: delay)
                } catch {
                    return
                }
                guard let self else { return }
                guard PunktoAccessibility.isGranted else {
                    awaitingItems = []
                    if controllerHides || !standaloneHiding.isEmpty { apply(hiding: hiding) }
                    return
                }
                guard started else { return }
                reapply()
                await finishApplying()
                guard !Task.isCancelled else { return }
                awaitingItems = Self.awaitingItems(awaitingItems.intersection(hiding), items: context.items)
                if awaitingItems.isEmpty { return }
            }
            self?.awaitingItems = []
        }
    }
}

// MARK: - Apps the controller can't hide

/// The kit won't assign an item MenuBarAgent draws for an app to a section, so an app with only such
/// items is hidden by bundle ID through the standalone session, alongside the controller.
extension PunktoHider {
    private func hideAppsTheControllerCannot() {
        let wanted = Self.appsHiddenByBundle(hiding: hiding, items: context.items).subtracting(opening.values)
        if wanted != standaloneHiding {
            applyStandalone(hiding: wanted)
        }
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
        guard opening.removeValue(forKey: identifier) != nil, PunktoAccessibility.isGranted else { return }
        hideAppsTheControllerCannot()
    }
}
