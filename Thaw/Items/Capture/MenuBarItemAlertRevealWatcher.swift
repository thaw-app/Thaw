//
//  MenuBarItemAlertRevealWatcher.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation
import MenuBarModel
import ThawModuleKit

// MARK: - MenuBarItemAlertReveals

/// Defaults-backed store of the items the user opted into revealing when
/// their icon changes, keyed by MenuBarItemTag.tagIdentifier.
@MainActor
enum MenuBarItemAlertReveals {
    static func identifiers() -> Set<String> {
        Set(Defaults.stringArray(forKey: .menuBarItemAlertReveals) ?? [])
    }

    /// The items to watch: the saved choice while Triggers is on, none while it is off.
    static func watched(saved: Set<String>, triggersOn: Bool) -> Set<String> {
        triggersOn ? saved : []
    }

    /// The saved items to watch under appState's Triggers module, or under triggersOn when given.
    /// Without an app state the module counts as off.
    static func watched(in appState: AppState?, triggersOn: Bool? = nil) -> Set<String> {
        watched(saved: identifiers(), triggersOn: triggersOn ?? appState?.moduleHost.isEnabled(.triggers) ?? false)
    }

    static func contains(_ identifier: String) -> Bool {
        identifiers().contains(identifier)
    }

    static func setEnabled(_ enabled: Bool, for identifier: String) {
        var current = identifiers()
        if enabled {
            current.insert(identifier)
        } else {
            current.remove(identifier)
        }
        Defaults.set(current.sorted(), forKey: .menuBarItemAlertReveals)
        MenuBarItemSwitchRevision.shared.bump()
    }
}

// MARK: - AlertRevealPolicy

/// Pure decision logic for whether an icon change or a backup start should reveal an item,
/// kept separate from the watcher so the throttling is unit-testable.
nonisolated struct AlertRevealPolicy {
    /// The minimum time between reveals of the same item, so an icon that
    /// animates continuously can't bounce its item in and out of the bar.
    var cooldown = Duration.seconds(45)

    private(set) var lastReveals: [String: ContinuousClock.Instant] = [:]
    private var lastStarts: [String: ContinuousClock.Instant] = [:]

    /// Returns whether identifier may reveal now, recording the reveal
    /// instant when it may.
    mutating func shouldReveal(_ identifier: String, now: ContinuousClock.Instant) -> Bool {
        if let last = lastReveals[identifier], last.duration(to: now) < cooldown {
            return false
        }
        lastReveals[identifier] = now
        return true
    }

    /// Returns whether a backup start may reveal identifier now. Only an earlier start holds it back,
    /// not an icon change. It counts as a reveal, so the icon turning as the backup starts adds no second one.
    mutating func shouldRevealStart(_ identifier: String, now: ContinuousClock.Instant) -> Bool {
        if let last = lastStarts[identifier], last.duration(to: now) < cooldown {
            return false
        }
        lastStarts[identifier] = now
        lastReveals[identifier] = now
        return true
    }
}

// MARK: - MenuBarItemAlertRevealWatcher

/// Temporarily reveals concealed items when their captured icon changes,
/// the "surface the item only when it's alerting" behavior. Piggybacks on
/// the image cache's capture stream, so it adds no captures of its own,
/// and reuses the section controller's temporary-reveal path (macOS 27).
@MainActor
final class MenuBarItemAlertRevealWatcher {
    private let diagLog = DiagLog(category: "MenuBarItemAlertRevealWatcher")

    /// The last-seen image per opted-in identifier. The first sighting only
    /// seeds the baseline; reveals require a change against it.
    private var baselines: [String: MenuBarItemGlyphCapture] = [:]

    private var policy = AlertRevealPolicy()
    private var cancellables = Set<AnyCancellable>()

    private(set) weak var appState: AppState?

    /// The saved choice as the Triggers page lists it. The watcher reads the saved one itself at each capture.
    let choices = AlertRevealChoices()

    func performSetup(
        with appState: AppState,
        center: NotificationCenter = DistributedNotificationCenter.default(),
        setBackupWatch: @escaping @MainActor (Bool) -> Void = { ExtraVisibilityChannel.watchBackupStarts($0) }
    ) {
        self.appState = appState
        observeBackupStarts(center: center, setBackupWatch: setBackupWatch)
        // MenuBarItemImageCache is @Observable, so captures arrive through
        // an Observations sequence.
        let task = Task { @MainActor [weak self, imageCache = appState.imageCache] in
            let changes = Observations { imageCache.capturesByTag }
            for await images in changes {
                guard let self else { return }
                process(images)
            }
        }
        AnyCancellable { task.cancel() }
            .store(in: &cancellables)
    }

    /// A concealed stand-in has no fresh pixels. Its helper can still report a backup start.
    private func observeBackupStarts(center: NotificationCenter, setBackupWatch: @escaping @MainActor (Bool) -> Void) {
        let identifier = SystemExtraStandIn.timeMachine.itemIdentifier
        let name = Notification.Name("\(ThawMenuBarIdentity.bundleIdentifier).extra.backupStarted")
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let appState = self.appState,
                      MenuBarItemAlertReveals.watched(in: appState).contains(identifier)
                else { return }
                let controller = appState.menuBarManager.sectionController
                guard Self.isConcealed(identifier, in: controller), self.policy.shouldRevealStart(identifier, now: .now) else { return }
                self.diagLog.info("Backup start reported for \(identifier); revealing temporarily")
                Self.reveal(identifier, through: controller)
            }
        }
        AnyCancellable { center.removeObserver(token) }.store(in: &cancellables)

        let task = Task { @MainActor [weak self] in
            let changes = Observations { [weak self] in
                _ = MenuBarItemSwitchRevision.shared.value
                return MenuBarItemAlertReveals.watched(in: self?.appState).contains(identifier)
            }
            for await enabled in changes {
                guard !Task.isCancelled else { return }
                setBackupWatch(enabled)
            }
        }
        AnyCancellable { task.cancel() }.store(in: &cancellables)
    }

    /// Only concealed items need surfacing; a visible item is already on screen.
    private static func isConcealed(_ identifier: String, in controller: any MenuBarSectionControlling) -> Bool {
        controller.sectionAssignment[identifier].map { $0 != .visible } ?? false
    }

    private static func reveal(_ identifier: String, through controller: any MenuBarSectionControlling) {
        controller.revealItemTemporarily(identifier)
        controller.scheduleTemporaryItemConcealUnlessHeld(identifier)
    }

    private func process(_ images: [MenuBarItemTag: MenuBarItemGlyphCapture]) {
        // Before setup this is an InertSectionController, whose reveal calls
        // are no-ops, so no extra guard is needed here.
        process(
            images,
            sectionController: appState?.menuBarManager.sectionController,
            triggersOn: appState?.moduleHost.isEnabled(.triggers) ?? false
        )
    }

    /// Compares images against the baselines and reveals what changed, through
    /// sectionController; nil, as when the app state is gone, reveals nothing.
    func process(
        _ images: [MenuBarItemTag: MenuBarItemGlyphCapture],
        sectionController: (any MenuBarSectionControlling)?,
        triggersOn: Bool = true,
        now: ContinuousClock.Instant = .now
    ) {
        // Icon changes are one of the triggers, so they stop with the Triggers module.
        let enabled = MenuBarItemAlertReveals.watched(
            saved: MenuBarItemAlertReveals.identifiers(),
            triggersOn: triggersOn
        )
        guard !enabled.isEmpty else {
            baselines.removeAll()
            return
        }
        guard let sectionController else {
            return
        }
        for (tag, image) in images {
            let identifier = tag.tagIdentifier
            guard enabled.contains(identifier) else {
                continue
            }
            let baseline = baselines[identifier]
            baselines[identifier] = image
            guard let baseline, !MenuBarItemGlyphCapture.isVisuallyEqual(baseline, image) else {
                continue
            }
            guard Self.isConcealed(identifier, in: sectionController), policy.shouldReveal(identifier, now: now) else {
                continue
            }
            diagLog.info("Icon change detected for \(identifier); revealing temporarily")
            Self.reveal(identifier, through: sectionController)
        }

        // Forget baselines for items that are no longer opted in or present.
        baselines = baselines.filter { enabled.contains($0.key) }
    }
}
