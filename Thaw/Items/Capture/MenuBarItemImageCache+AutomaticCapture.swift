//
//  MenuBarItemImageCache+AutomaticCapture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import CoreGraphics
import Foundation
import MenuBarModel
import Observation

extension MenuBarItemImageCache {
    /// How often the automatic capture looks for a quiet moment while pictures are missing.
    private static let automaticCaptureInterval: TimeInterval = 15

    /// The hidden items Capture Hidden Items would give their first good picture, by tag identifier.
    @MainActor
    var hiddenItemsNeedingPictures: Set<String> {
        appState == nil ? [] : concealedPrewarm().itemsNeedingPictures
    }

    /// Those of them Capture Hidden Items would reveal if it ran now.
    @MainActor
    var hiddenItemsCapturableNow: Set<String> {
        appState == nil ? [] : concealedPrewarm().itemsCapturableNow
    }

    /// The pass the automatic capture runs: only those of the items named that miss a picture, and nothing reported back.
    /// No Thaw window is open then, so the pass holds its own allowance to capture.
    @MainActor
    func captureMissingHiddenItemPictures(of identifiers: Set<String>) async {
        guard let appState else { return }
        appState.navigationState.beginBackgroundCapture()
        defer { appState.navigationState.endBackgroundCapture() }
        await concealedPrewarm().capture(sections: [.hidden, .alwaysHidden], onlyMissingImages: true, among: identifiers, tally: nil)
    }

    /// Starts the automatic capture over this cache and the live bar. It lives until the token is released.
    @MainActor
    func startAutomaticCapture(for appState: AppState, itemChanges: some Publisher<Void, Never>) -> AnyCancellable {
        Self.keepLooking(
            AutomaticHiddenItemCapture(environment: automaticCaptureEnvironment(for: appState)),
            layout: appState.settings.layout,
            screenRecording: appState.permissions.screenRecording,
            itemChanges: itemChanges
        )
    }

    /// Has the capture look for missing pictures when its settings or the Screen Recording grant change,
    /// and after itemChanges. Nothing else wakes a capture that waits for one of them.
    @MainActor
    static func keepLooking(
        _ capture: AutomaticHiddenItemCapture,
        layout: LayoutSettings,
        screenRecording: Permission,
        itemChanges: some Publisher<Void, Never>
    ) -> AnyCancellable {
        // Slower than the recapture's debounce: nothing on screen is waiting for these pictures.
        let items = itemChanges
            .debounce(for: .seconds(2), scheduler: DispatchQueue.main)
            .sink { capture.noteChange() }
        let task = Task { @MainActor in
            var wasEnabled = false
            let changes = Observations {
                [layout.captureHiddenItemsAutomatically, layout.alwaysUseAppIconForMenuBarItems, screenRecording.hasPermission]
            }
            for await settings in changes {
                // Turning it on is asking again, so an item tried before gets another try.
                if settings[0], !wasEnabled {
                    capture.forgetTries()
                }
                wasEnabled = settings[0]
                capture.noteChange()
            }
        }
        return AnyCancellable {
            task.cancel()
            items.cancel()
        }
    }

    /// The live app as the automatic capture reads it.
    @MainActor
    func automaticCaptureEnvironment(for appState: AppState) -> AutomaticHiddenItemCapture.Environment {
        let layout = appState.settings.layout
        return AutomaticHiddenItemCapture.Environment(
            isEnabled: { layout.captureHiddenItemsAutomatically },
            usesAppIcons: { layout.alwaysUseAppIconForMenuBarItems },
            mayReveal: { [weak appState] in ConcealedPrewarmGate.mayReveal(for: appState) },
            itemsNeedingPictures: { [weak self, weak appState] in
                guard let self, let appState else { return [] }
                return self.hiddenItemsNeedingPictures.subtracting(Self.switchedOffItemIdentifiers(in: appState))
            },
            displaysAwake: { IdleGate.shared.mayRunIdleWork },
            isCaptureRunning: { [weak self] in self?.prewarmSlot.isHeld ?? false },
            isScreenLocked: { [weak self] in self?.screenIsLocked() ?? true },
            isPanelOpen: { [weak appState] in appState?.navigationState.hasVisibleCaptureUI ?? false },
            isZenModeActive: { [weak appState] in appState?.menuBarManager.isZenModeActive ?? false },
            isMenuBarHidden: { [weak appState] in appState?.menuBarManager.isMenuBarHiddenBySystem ?? false },
            isMenuBarFull: { [weak appState] in
                guard let appState else { return false }
                let displayID = appState.itemInventory.itemDisplayID ?? Bridging.activeMenuBarDisplayID
                return appState.menuBarManager.sectionController.isNativeOverflowActive(on: displayID)
            },
            secondsSinceInput: { Self.secondsSinceHardwareInput() },
            isMenuOpen: { [weak appState] in await appState?.itemManager.menuOpenMonitor.isAnyMenuOpen() ?? false },
            isScreenShared: { PresentationMonitor.isScreenShownToOthers },
            loadSavedPictures: { [weak self, weak appState] in
                // The Thaw Bar refreshes this list as it opens; a pass can come long before one does.
                if let appState {
                    appState.menuBarManager.nativeAppHidingExperiment.refreshUserSwitchedOffApps(among: appState.itemInventory.managedItems)
                }
                self?.idleTrimTask?.cancel()
                self?.idleTrimTask = nil
                self?.loadFromDiskIfNeeded()
                await self?.diskLoadTask?.value
            },
            capture: { [weak self] in await self?.captureMissingHiddenItemPictures(of: $0) },
            releasePictures: { [weak self] in
                if self?.hasVisibleCaptureConsumer() == false {
                    self?.scheduleIdleTrim()
                }
            },
            repeating: { tick in
                IdleGate.shared.repeating(every: Self.automaticCaptureInterval, tolerance: Self.automaticCaptureInterval / 3, tick: tick)
            }
        )
    }

    /// The hidden items of apps the person switched off in System Settings. macOS never draws those,
    /// so no pass can photograph them and none should start for their sake.
    @MainActor
    private static func switchedOffItemIdentifiers(in appState: AppState) -> Set<String> {
        let switchedOff = appState.menuBarManager.nativeAppHidingExperiment.userSwitchedOffBundleIDs
        guard !switchedOff.isEmpty else { return [] }
        let hidden = [MenuBarSection.Name.hidden, .alwaysHidden].flatMap { appState.itemInventory.itemCache[$0] }
        let drawn = UserSwitchedOffApps.excluding(hidden, switchedOff: switchedOff)
        return Set(hidden.map(\.tag.tagIdentifier)).subtracting(drawn.map(\.tag.tagIdentifier))
    }

    /// Seconds since the keyboard, pointer or trackpad was last touched. Events that apps post don't
    /// count, so neither a reveal nor an automation tool reads as someone at the Mac.
    private static nonisolated func secondsSinceHardwareInput() -> TimeInterval {
        let types: [CGEventType] = [
            .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged,
            .scrollWheel, .keyDown, .flagsChanged,
        ]
        return types.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? .infinity
    }
}
