//
//  AppDelegate+SettingsURLs.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension AppDelegate {
    /// Routes thaw:// actions and settings requests; requests that need authorization go through handleSettingsURL.
    func handleURL(_ url: URL, sender: SettingsURISender? = nil) {
        // Nothing below is set up while the reduced mode runs.
        if ReducedModeController.shared.isRunning {
            ReducedModeController.shared.handle(url, senderIsApproved: SettingsURIHandler.isApproved(sender))
            return
        }

        let request = SettingsURIParser.parse(url)
        if request.requiresAuthorization {
            handleSettingsURL(url, request: request, sender: sender)
            return
        }

        switch request.route {
        case .action(.openSettings):
            showSettingsPage(from: url)
            openSettingsWindow()
        case .action(.itemHints):
            appState.itemHints.toggle()
        case let .action(action):
            // The hotkey's actions, so toggle-layout-editor opens the quick-edit panel, not Settings.
            action.hotkeyAction?.perform(appState: appState)
        default:
            appState.diagLog.warning("Received unrecognized thaw:// URL: \(url.absoluteString)")
        }
    }

    /// Settings opens on the page it last showed unless the link names one, as in thaw://open-settings?pane=Widgets.
    private func showSettingsPage(from url: URL) {
        let pane = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "pane" }?.value
        guard let page = pane.flatMap(SettingsNavigationIdentifier.init(storedValue:)) else { return }
        appState.navigationState.settingsNavigationIdentifier = page
    }

    /// Runs a request that needs the Settings URI switch and an approved sender.
    private func handleSettingsURL(_ url: URL, request: SettingsURIRequest, sender: SettingsURISender?) {
        // A built-in trusted sender works out of the box; everyone else needs the feature on.
        guard SettingsURIHandler.isEnabled()
            || SettingsURIHandler.isBuiltInTrustedSender(sender)
        else {
            appState.diagLog.debug("Settings URI is disabled, ignoring: \(url.absoluteString)")
            return
        }

        // Handle version get request without auth (read-only metadata)
        if request.isVersionRead, case let .get(query) = request.route {
            handleGetRequest(query, sender: nil)
            return
        }

        guard let identity = determineEffectiveSender(url: url, sender: sender) else {
            appState.diagLog.debug("Settings URI: Cannot identify the sender, ignoring: \(url.absoluteString)")
            return
        }

        if request.route == .authorize {
            if !SettingsURIHandler.isWhitelisted(sender: identity) {
                _ = SettingsURIHandler.promptForAuthorization(sender: identity)
            }
            return
        }

        // Verify sender is whitelisted, or prompt for first-time authorization
        if !SettingsURIHandler.isWhitelisted(sender: identity) {
            let approved = SettingsURIHandler.promptForAuthorization(sender: identity)
            guard approved else {
                // Declined authorization fails silently.
                return
            }
        }

        if case let .malformed(host) = request.route {
            appState.diagLog.warning("Settings URI \(host): missing required parameters in \(url.absoluteString)")
            return
        }
        dispatchAuthorizedRoute(request.route, sender: identity)
    }

    /// Runs a route whose sender passed the whitelist check.
    private func dispatchAuthorizedRoute(_ route: SettingsURIRoute, sender identity: SettingsURISender) {
        switch route {
        case let .set(key, value, displayUUID):
            handleSetRequest(key: key, value: value, displayUUID: displayUUID, sender: identity.bundleIdentifier)
        case let .toggle(key, displayUUID):
            handleToggleRequest(key: key, displayUUID: displayUUID, sender: identity.bundleIdentifier)
        case let .get(query):
            handleGetRequest(query, sender: identity)
        case let .revealItem(bundle, itemID, hold):
            handleRevealItemRequest(bundle: bundle, itemID: itemID, hold: hold, sender: identity.bundleIdentifier)
        case let .releaseItem(bundle, itemID):
            handleReleaseItemRequest(bundle: bundle, itemID: itemID, sender: identity.bundleIdentifier)
        case let .launcher(operation, query):
            handleLauncherRequest(LauncherURIRequest(operation: operation, query: query), sender: identity)
        case let .proxyPress(bundle):
            handleProxyPressRequest(bundle: bundle, sender: identity.bundleIdentifier)
        case .captureHiddenItems, .toggleThawBar:
            handleParameterlessRequest(route, sender: identity.bundleIdentifier)
        case let .dumpItems(callback):
            handleDumpItemsRequest(callback: callback, sender: identity)
        case .authorize, .action, .malformed, .unrecognized:
            break
        }
    }

    /// The sender identified from its code signature, or in DEBUG builds a manual override
    /// that carries no signature and so never matches a stored approval.
    private func determineEffectiveSender(url: URL, sender: SettingsURISender?) -> SettingsURISender? {
        if let sender {
            return sender
        }

        #if DEBUG
            // Debug-only override supports Terminal 'open' testing when sender detection fails.
            if let manualBundleId = extractManualBundleId(from: url) {
                appState.diagLog.warning("Settings URI: Using DEBUG manual bundleId=\(manualBundleId) - FOR TESTING ONLY")
                return SettingsURISender(bundleIdentifier: manualBundleId, teamIdentifier: nil, codeHash: nil)
            }
        #endif

        return nil
    }

    #if DEBUG
        /// Extracts manual bundleId from URL query parameter (DEBUG builds only).
        private func extractManualBundleId(from url: URL) -> String? {
            guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let bundleId = components.queryItems?.first(where: { $0.name == "bundleId" })?.value,
                  !bundleId.isEmpty
            else {
                return nil
            }
            return bundleId
        }
    #endif

    /// Handles thaw://set?key=X&value=Y.
    private func handleSetRequest(key: String, value: String, displayUUID: String?, sender: String) {
        if !SettingsURIHandler.handleSet(key: key, value: value, sender: sender, displayUUID: displayUUID) {
            appState.diagLog.warning("Settings URI set: failed to set \(key) = \(value)")
        }
    }

    /// Handles thaw://toggle?key=X.
    private func handleToggleRequest(key: String, displayUUID: String?, sender: String) {
        if !SettingsURIHandler.handleToggle(key: key, sender: sender, displayUUID: displayUUID) {
            appState.diagLog.warning("Settings URI toggle: failed to toggle \(key)")
        }
    }

    /// thaw://reveal-item?bundle=X or ?item-id=Y reveals one item without its section.
    /// Reconceals with the Thaw Bar click path's menu-open-aware delay, unless
    /// hold=true asks to keep it shown until thaw://release-item.
    private func handleRevealItemRequest(bundle: String?, itemID: String?, hold: Bool, sender: String) {
        let sectionController = appState.menuBarManager.sectionController
        guard sectionController.isOperational else {
            appState.diagLog.warning("Settings URI reveal-item: per-item reveal is unavailable on this OS")
            return
        }

        guard let identifier = SettingsURIHandler.resolveRevealItemIdentifier(
            bundle: bundle,
            itemID: itemID,
            sectionAssignment: sectionController.sectionAssignment
        ) else {
            appState.diagLog.warning("Settings URI reveal-item: missing or ambiguous bundle/item-id")
            return
        }

        if hold {
            heldItemReveals.hold(identifier, for: sender)
            appState.diagLog.info("Settings URI reveal-item: holding \(identifier) for sender \(sender)")
            return
        }
        appState.itemManager.revealTemporarily(identifier, controller: sectionController)
        sectionController.scheduleTemporaryItemConcealUnlessHeld(identifier)
        appState.diagLog.info("Settings URI reveal-item: revealed \(identifier) for sender \(sender)")
    }

    /// thaw://release-item?bundle=X or ?item-id=Y lets go of a hold; the item hides once nobody holds it.
    /// A bundle matches every held item of that app, since its items may have changed since the hold.
    private func handleReleaseItemRequest(bundle: String?, itemID: String?, sender: String) {
        let released = heldItemReveals.release(bundle: bundle, itemID: itemID, for: sender)
        guard !released.isEmpty else {
            appState.diagLog.warning("Settings URI release-item: missing, ambiguous or not held bundle/item-id")
            return
        }
        appState.diagLog.info("Settings URI release-item: released \(released.joined(separator: ", ")) for sender \(sender)")
    }

    /// Handles the launcher operations, including get-appearance.
    /// The work is async because activation and profile layout report an outcome once they finish.
    private func handleLauncherRequest(_ request: LauncherURIRequest, sender: SettingsURISender) {
        let state = appState
        Task {
            await SettingsURIHandler.handleLauncherRequest(request, sender: sender, appState: state)
        }
    }

    /// Handles thaw://get?key=X&callback=Y.
    /// sender is nil only for the public version read.
    private func handleGetRequest(_ query: SettingsURIGetQuery, sender: SettingsURISender?) {
        let success = SettingsURIHandler.handleGet(
            key: query.key,
            displayUUID: query.displayUUID,
            callback: query.callback,
            broadcast: query.broadcast,
            requestId: query.requestId,
            recipient: sender
        )

        if !success {
            appState.diagLog.warning("Settings URI get: failed to get \(query.key ?? "unknown")")
        }
    }
}
