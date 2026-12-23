//
//  AppDelegate.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import PlatformRuntimeKit
import SwiftUI
import ThawAXCore
import ThawUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let appState = AppState()
    private var isPreparingForTermination = false
    private var hasRepliedToTerminationRequest = false
    private var terminationAttemptID = UUID()
    private var terminationTimeoutTask: Task<Void, Never>?
    /// Per-item descenders; inert unless the setting is turned on.
    private let notchPanelController = NotchPanelController()
    /// Items modules keep shown with thaw://reveal-item?hold=true; a module's
    /// holds go when it stops running.
    lazy var heldItemReveals: HeldItemReveals = {
        let holds = HeldItemReveals(
            reveal: { [unowned self] in appState.itemManager.revealForHold($0, controller: appState.menuBarManager.sectionController) },
            conceal: { [unowned self] in appState.menuBarManager.sectionController.concealReleasedItem($0) }
        )
        appState.moduleHost.onModuleQuit = { [weak holds] in holds?.releaseAll(for: $0) }
        holds.makeCurrent()
        return holds
    }()

    #if DEBUG
        /// Check both Xcode flags because previews may use either the preview or playground environment.
        private var isRunningForPreviews: Bool {
            let environment = ProcessInfo.processInfo.environment
            return environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" || environment["XCODE_RUNNING_FOR_PLAYGROUNDS"] == "1"
        }
    #endif
}

extension AppDelegate {
    // MARK: NSApplicationDelegate Methods

    func applicationWillFinishLaunching(_: Notification) {
        LiveApp.register(self)
        ThawHUD.menuBarHeight = { $0.getMenuBarHeightEstimate() }
        guard !TestHosting.isActiveInProcess else { return }
        #if DEBUG
            // Don't perform setup if running as a preview.
            if isRunningForPreviews {
                return
            }
        #endif

        // Another copy must be resolved before this one touches the menu bar, permissions or native hiding.
        guard SingleInstanceGuard.enforce() else { return }

        // Set AX timeout before creating elements: synchronous IPC can stall when a target stops pumping events.
        // Override with defaults write com.stonerl.Thaw axMessagingTimeout -float <seconds>.
        AXElement.defaultMessagingTimeout = Float(
            max(0, (Defaults.object(forKey: .axMessagingTimeout) as? Double) ?? 0)
        )

        NSSplitViewItem.swizzle()
        MigrationManager().migrateAll()

        // Overflow spacer is inert unless Thaw.debugOverflowSpacerWidth is positive; once the key exists, changes apply without relaunch.
        OverflowSpacer.shared.performSetup(itemManager: appState.itemManager)

        // Descenders observe their setting live and use app state to hit-test on-screen items.
        notchPanelController.performSetup(with: appState, displayInvalidations: appState.displayEnvironment.invalidations)

        // Register thaw:// early so external tools can trigger background actions; individual actions may activate Thaw.
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleURLAppleEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    func applicationDidFinishLaunching(_: Notification) {
        // Hide the main menu's items to add additional space to the
        // menu bar when we are the focused app.
        for item in NSApp.mainMenu?.items ?? [] {
            item.isHidden = true
        }

        // Allow hiding the mouse while the app is in the background
        // to make menu bar item movement less jarring.
        Bridging.setConnectionProperty(true, forKey: "SetsCursorInBackground")

        #if DEBUG
            // Don't perform setup if running as a preview.
            if isRunningForPreviews {
                return
            }
        #endif

        guard !TestHosting.isActiveInProcess else { return }
        ConflictingAppDetector.showWarningIfNeeded()
        let permissionsState = appState.permissions.permissionsState
        appState.permissions.diagLog.debug("Permissions at launch: \(permissionsState)")
        appState.launch(withPermissions: permissionsState != .missing)

        // Share the window's onboarding inputs so the delegate neither opens an empty window nor skips a needed one.
        let stage = OnboardingSequencer.stage(
            hasCompletedFirstLaunch: Defaults.bool(forKey: .hasCompletedFirstLaunch),
            hasSeenOnboarding: Defaults.bool(forKey: .hasSeenOnboarding),
            accessibilityGranted: appState.permissions.permissionsState != .missing,
            seenOnboardingVersion: Defaults.integer(forKey: .onboardingVersion),
            currentOnboardingVersion: Constants.currentOnboardingVersion
        )

        // Never show onboarding and What's New together; onboarding already includes release notes.
        if ReducedModeController.shared.isRunning {
            // The reduced mode has no windows of its own and asks for nothing.
        } else if stage != .none {
            appState.openWindow(.permissions)
        } else {
            // Upgrade notes appear once per version, only outside the onboarding/permissions path.
            appState.presentWhatsNewForUpgradeIfNeeded()
        }
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // Background reopens from another app's activation cycle, such as Siri sends, must not steal focus with Settings.
        guard !hasVisibleWindows else { return true }
        guard NSWorkspace.shared.frontmostApplication == NSRunningApplication.current else {
            appState.diagLog.debug("Ignoring reopen: another app is frontmost (likely an activation cycle)")
            return true
        }
        appState.diagLog.debug("Handling reopen from app icon click")
        openSettingsWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool {
        appState.restoreAccessoryPolicyIfUnused()
        return false
    }

    func applicationSupportsSecureRestorableState(_: NSApplication) -> Bool {
        // This only declares secure coding for restorable state; window
        // restoration itself is switched off per scene in ThawWindow.
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if NativeVisibilityRecoveryLaunch.isHandingOff {
            // Do not release reveal holds or run layout reconciliation during recovery handoff.
            appState.menuBarManager.tearDownControlItemsForTermination()
            return .terminateNow
        }
        guard !isPreparingForTermination, !AppIntentsIdleQuit.refusesCurrentRequest() else {
            return isPreparingForTermination ? .terminateLater : .terminateCancel
        }

        let attemptID = UUID()
        terminationAttemptID = attemptID
        terminationTimeoutTask?.cancel()
        isPreparingForTermination = true
        hasRepliedToTerminationRequest = false
        appState.diagLog.info("Application asked to terminate \(QuitRequestSource.current()) - restoring blocked items asynchronously")

        Task { @MainActor in
            await appState.itemManager.prepareForTermination()
            guard terminationAttemptID == attemptID else { return }
            // macOS 27 can leave dead status icons on exit; remove them explicitly and let MenuBarAgent reclaim them before quitting.
            appState.menuBarManager.tearDownControlItemsForTermination()
            // Persist updated concealed flags after pending drag membership is adopted.
            await appState.imageCache.saveToDiskIfPopulatedAndLand()
            try? await Task.sleep(for: .milliseconds(150))
            guard terminationAttemptID == attemptID else {
                return
            }
            terminationTimeoutTask?.cancel()
            replyToTerminationRequest(sender, timedOut: false)
        }

        terminationTimeoutTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                return
            }
            guard terminationAttemptID == attemptID else {
                return
            }
            replyToTerminationRequest(sender, timedOut: true)
        }

        return .terminateLater
    }

    func applicationWillTerminate(_: Notification) {
        appState.diagLog.info("Application will terminate")
        if NativeVisibilityRecoveryLaunch.isHandingOff {
            // Capture changes since launch began. Leave the original journal intact
            // for recovery instead of clearing it through the normal cached reader.
            do {
                try NativeAppVisibilityRecovery().preserveRecoveryRecords()
            } catch {
                appState.diagLog.error("Could not checkpoint visibility recovery; original journal retained: \(error.localizedDescription)")
            }
        } else {
            appState.menuBarManager.nativeAppHidingExperiment.prepareForTermination()
        }
        appState.menuBarManager.systemExtraTakeover.prepareForTermination()
        appState.moduleHost.stopAll()
        // Balance the layout-table security scope before exit.
        MenuBarLayoutTableAccess.shared.release()
    }

    // MARK: URL Events

    /// Handles kAEGetURL Apple Events and forwards thaw:// URLs to handleURL(_:sender:).
    @objc private func handleURLAppleEvent(
        _ event: NSAppleEventDescriptor,
        withReplyEvent _: NSAppleEventDescriptor
    ) {
        guard
            let urlString = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
            let url = URL(string: urlString),
            url.scheme?.lowercased() == "thaw"
        else { return }

        handleURL(url, sender: SettingsURISender.identify(from: event))
    }

    private func replyToTerminationRequest(
        _ sender: NSApplication,
        timedOut: Bool
    ) {
        guard !hasRepliedToTerminationRequest else {
            return
        }

        hasRepliedToTerminationRequest = true
        isPreparingForTermination = false
        terminationTimeoutTask?.cancel()
        terminationTimeoutTask = nil

        if timedOut {
            appState.diagLog.warning("Blocked item restore operation timed out during app termination")
        } else {
            appState.diagLog.info("Blocked item restore operation completed during app termination")
        }

        sender.reply(toApplicationShouldTerminate: true)
    }

    @objc func openWhatsNewWindow() {
        Task { @MainActor in
            appState.activate(withPolicy: appState.userWindowActivationPolicy)
            appState.openWindow(.whatsNew)
        }
    }

    @objc func openSettingsWindow() {
        appState.prepareSettingsPresentation()
        appState.diagLog.debug("Opening settings window from app icon/dock/menu click")

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            appState.activate(withPolicy: appState.userWindowActivationPolicy)
            appState.openWindow(.settings)
        }
    }
}
