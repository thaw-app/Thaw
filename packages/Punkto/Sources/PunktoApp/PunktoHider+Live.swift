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
    /// Set while the standalone session holds a hide, so handing over to the read bar releases it.
    private var standaloneHides = false
    private var refresh: Task<Void, Never>?
    private var observers: [any NSObjectProtocol] = []

    /// Set while the order engine is on: picks what is assigned (replacing `assignment`), and hears
    /// what was assigned so it can author the hidden section's order.
    var makeAssignment: ((Set<String>, [MenuBarItem]) -> [String: MenuBarSectionName])?
    var didAssign: (([MenuBarItem]) -> Void)?

    /// How long after an app launches or quits the bar is read again, so its items have appeared.
    private static let settleDelay = Duration.seconds(1)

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
            return applyStandalone(hiding: bundleIDs)
        }
        // The read bar's controller has its own session; the standalone one keeps hiding until told to show.
        if standaloneHides, !applyStandalone(hiding: []) {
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
            standaloneHides = !bundleIDs.isEmpty
        }
        return reached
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
            controller.resetAssignment(to: makeAssignment?(hiding, context.items) ?? Self.assignment(hiding: hiding, items: context.items))
            didAssign?(context.items)
            controller.refresh(forceReapply: true)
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
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reapplyAfterSettling() }
            })
        }
    }

    private func reapplyAfterSettling() {
        Task { [weak self] in
            try? await Task.sleep(for: Self.settleDelay)
            guard let self else { return }
            if PunktoAccessibility.isGranted {
                if started { reapply() }
            } else if standaloneHides {
                applyStandalone(hiding: hiding)
            }
        }
    }
}
