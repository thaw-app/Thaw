//
//  NativeAppHidingExperiment.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Observation
import PlatformRuntimeKit

/// What happens to the user's choice of native hiding when it cannot start.
nonisolated enum NativeHidingStart {
    /// A start that fails at launch keeps the choice. The read can fail then for reasons the user did
    /// nothing to cause, such as a grant that did not resume after an update, and switching the choice
    /// off silently loses it. The session falls back to the usual hiding and Settings says why.
    /// A start the user just asked for goes back to off, so the switch shows what is running.
    /// Without Full there is nothing to go back to, so every failed start keeps it.
    static func keepsChoice(afterFailedStartAtLaunch isLaunch: Bool, fullAvailable: Bool = HidingMethod.isFullAvailable) -> Bool {
        isLaunch || !fullAvailable
    }

    /// Without Full, Native runs whatever an older version, a link or a reset stored.
    /// True when it stored Native over that choice.
    @MainActor
    static func storesNative(in settings: LayoutSettings, fullAvailable: Bool = HidingMethod.isFullAvailable) -> Bool {
        guard !settings.enableNativeAppHiding, !fullAvailable else { return false }
        settings.enableNativeAppHiding = true
        return true
    }

    /// What Settings says after a start the user asked for fails. The choice going back to Standard
    /// would otherwise look like the picker ignoring the click.
    static func failureNotice(reason: String?) -> String {
        let reason = reason ?? String(localized: "macOS gave no reason.")
        return String(localized: "Native didn't start, so \(Constants.displayName) is using Full: \(reason)")
    }

    /// Why this session uses Standard while Native stays chosen, or nil when Native is running.
    /// An unreadable record has its own notice with the way out, so it gives no reason here.
    static func fallbackReason(
        nativeChosen: Bool,
        isActive: Bool,
        journalNeedsAttention: Bool,
        lastError: String?
    ) -> String? {
        guard nativeChosen, !isActive, !journalNeedsAttention else { return nil }
        return lastError
    }

    /// The hiding method can change only while native hiding is able to act on the change.
    static func allowsMethodChange(journalNeedsAttention: Bool) -> Bool {
        !journalNeedsAttention
    }
}

/// Follows the switch for native app hiding, supplying the file grant and
/// turning the switch off when the user turns it on and NativeAppHidingController cannot start.
@MainActor
@Observable
final class NativeAppHidingExperiment {
    /// What the app last sent about Native hiding; set only in the settings process.
    private var mirrored: LayoutState.NativeHiding?

    var isActive: Bool {
        mirrored?.isActive ?? controller.isActive
    }

    var lastError: String? {
        mirrored.map(\.lastError) ?? controller.lastError
    }

    /// Why the last start the user asked for failed, until they try Native again.
    private(set) var failedStartNotice: String?

    func mirror(_ state: LayoutState.NativeHiding) {
        guard mirrored != state else { return }
        mirrored = state
        failedStartNotice = state.failedStartNotice
    }

    /// Apps the user switched off in System Settings, as of the last refresh.
    private(set) var userSwitchedOffBundleIDs: Set<String> = []

    /// A watchable copy of isActive, set at each start and stop; the controller itself isn't observable.
    private(set) var isRunning = false {
        didSet { Self.setHidesModuleItemsSingly(isRunning) }
    }

    /// The Widgets module hides its items one by one, but only while Native hiding runs.
    private static func setHidesModuleItemsSingly(_ hidesSingly: Bool) {
        MenuBarItemGrouping.setSinglyHiddenBundles(hidesSingly ? [ModuleItemHiding.bundleIdentifier] : [])
    }

    /// What the app last sent about whether Native hiding runs; set only in the settings process.
    private var mirroredIsRunning: Bool?

    /// Whether Native hiding runs in the app process; the settings process answers from what the app last sent.
    var isRunningInApp: Bool {
        mirroredIsRunning ?? isActive
    }

    func mirrorIsRunning(_ running: Bool) {
        if mirroredIsRunning != running {
            mirroredIsRunning = running
            Self.setHidesModuleItemsSingly(running)
        }
    }

    /// Reads which of these items' apps are switched off in System Settings without being in
    /// Thaw's record. Named explicitly, so the read works with either hiding method; one that
    /// fails, as without access to the system list, keeps the last answer.
    func refreshUserSwitchedOffApps(among items: [MenuBarItem]) {
        let candidates = UserSwitchedOffApps.bundleIDs(of: items)
        guard !candidates.isEmpty, let switchedOff = try? controller.unjournaledHiddenApps(among: candidates) else { return }
        let bundleIDs = UserSwitchedOffApps.bundleIDs(switchedOff: switchedOff, ownedByThaw: ExtraVisibilityChannel.keepsOffSystemList)
        if bundleIDs != userSwitchedOffBundleIDs {
            userSwitchedOffBundleIDs = bundleIDs
        }
    }

    /// The apps among these switched off in System Settings without being in Thaw's record. Empty when the read fails.
    func userSwitchedOff(among bundleIDs: Set<String>) -> Set<String> {
        guard !bundleIDs.isEmpty, let switchedOff = try? controller.unjournaledHiddenApps(among: bundleIDs) else { return [] }
        return UserSwitchedOffApps.bundleIDs(switchedOff: switchedOff, ownedByThaw: ExtraVisibilityChannel.keepsOffSystemList)
    }

    /// Takes the app's answer, for the settings process: it previews the Thaw Bar and never opens one.
    func mirrorUserSwitchedOffApps(_ bundleIDs: Set<String>) {
        if bundleIDs != userSwitchedOffBundleIDs {
            userSwitchedOffBundleIDs = bundleIDs
        }
    }

    /// Apps Native hiding had switched off when the current reveal began. The reveal switches them
    /// back on, and macOS decides where they appear.
    @ObservationIgnored private(set) var switchedOnForReveal: Set<String> = []

    /// Read before the reveal switches the apps back on, after which none read as hidden. A reveal
    /// that widens one already on screen keeps the apps the first one switched on.
    func noteRevealStarting(hiddenBundleIDs: Set<String>, alreadyRevealed: Bool) {
        switchedOnForReveal = alreadyRevealed ? switchedOnForReveal.union(hiddenBundleIDs) : hiddenBundleIDs
    }

    /// True while apps hidden in an earlier session could not be shown again at launch.
    var previousSessionRecoveryFailed: Bool {
        mirrored?.previousRecoveryFailed ?? controller.previousSessionRecoveryFailed
    }

    /// True while Thaw's record of the apps it hid exists but can't be read.
    /// Native hiding changes nothing until the user sets the record aside, so
    /// the hiding method stays as it is until then.
    var journalNeedsAttention: Bool {
        mirrored?.recordNeedsAttention ?? controller.journalNeedsAttention
    }

    @ObservationIgnored private let controller: NativeAppHidingController

    @ObservationIgnored let hidingOrder = SectionHidingOrder(environment: .init(hideOwned: ExtraVisibilityChannel.hide))

    /// Offers apps an older version may have left switched off.
    let restoreOffer: HiddenAppsRestoreOffer

    init() {
        let appListAccess = PickedFileAccess.controlCenterAppList
        let controller = NativeAppHidingController(environment: .init(
            activateAccess: { appListAccess.activateIfNeeded() },
            requestAccess: { appListAccess.requestAccessViaOpenPanel() },
            ownsBundle: ExtraVisibilityChannel.keepsOffSystemList,
            hideOwnedBundles: { [hidingOrder] in hidingOrder.deliver($0) }
        ))
        self.controller = controller
        restoreOffer = HiddenAppsRestoreOffer(environment: .init(
            findCandidates: { (try? controller.unjournaledHiddenApps()) ?? [] },
            showApps: { try controller.showApps($0) },
            isAnswered: { Defaults.bool(forKey: .hasAnsweredHiddenAppsRestoreOffer) },
            markAnswered: { Defaults.set(true, forKey: .hasAnsweredHiddenAppsRestoreOffer) }
        ))
    }

    @ObservationIgnored private var observationTask: Task<Void, Never>?
    @ObservationIgnored private weak var settings: LayoutSettings?

    deinit {
        observationTask?.cancel()
    }

    @ObservationIgnored private var moduleItems: ModuleItemHiding?

    /// Bundles that have some of their items hidden and the others on the bar.
    var partlyHiddenBundleIDs: Set<String> {
        moduleItems?.hiddenItems.isEmpty == false ? [ModuleItemHiding.bundleIdentifier] : []
    }

    /// Run before the section engine starts, even when the experiment is off. The saved choice stands in for
    /// isRunning until the start, so nothing gathers the module's items into one section before it.
    func recoverPreviousSession(in menuBarManager: MenuBarManager, settings: LayoutSettings) {
        hidingOrder.attach(to: menuBarManager)
        Self.setHidesModuleItemsSingly(settings.enableNativeAppHiding || !HidingMethod.isFullAvailable)
        controller.recoverPreviousSession()
    }

    /// `beforeStopping` runs while Native still hides its apps.
    func start(
        controller sectionController: RuntimeSectionController,
        settings: LayoutSettings,
        context: RuntimeSectionContextAdapter,
        beforeStopping: @escaping @MainActor () async -> Void = { /* Nothing to do first. */ }
    ) {
        moduleItems = .live(controller: sectionController, context: context) { [weak self] in self?.isActive == true }
        controller.attach(to: sectionController)
        self.settings = settings
        // Before the first start, which takes over the apps it hides.
        restoreOffer.captureCandidates()
        observationTask?.cancel()
        observationTask = Task { [weak self, weak settings] in
            guard let settings else { return }
            // The first value is the stored choice as the app starts; later ones are the user's.
            var isLaunch = true
            for await enabled in Observations({ settings.enableNativeAppHiding }) {
                guard !Task.isCancelled, let self else { return }
                if NativeHidingStart.storesNative(in: settings) { continue }
                defer { isLaunch = false }
                if enabled {
                    enable(settings: settings, isLaunch: isLaunch)
                } else {
                    await beforeStopping()
                    controller.disable()
                }
                isRunning = controller.isActive
            }
        }
    }

    /// Moves the unreadable record aside after the user agreed, then starts
    /// Native again when it is chosen. Apps hidden under the old record stay
    /// switched off until the user picks them in the restore offer.
    func setAsideUnreadableRecord() throws {
        try controller.discardUnreadableJournal()
        restoreOffer.offerAfterSettingRecordAside()
        guard let settings, settings.enableNativeAppHiding, !controller.isActive else { return }
        enable(settings: settings, isLaunch: false)
        isRunning = controller.isActive
    }

    private func enable(settings: LayoutSettings, isLaunch: Bool) {
        failedStartNotice = nil
        if !controller.enable(), !NativeHidingStart.keepsChoice(afterFailedStartAtLaunch: isLaunch) {
            failedStartNotice = NativeHidingStart.failureNotice(reason: controller.lastError)
            settings.enableNativeAppHiding = false
        }
    }

    func prepareForTermination() {
        observationTask?.cancel()
        controller.prepareForTermination()
        hidingOrder.finish()
    }
}
