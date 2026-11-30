//
//  AppDelegate+DiagnosticURLs.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The thaw:// requests for diagnosing a menu bar. dispatchAuthorizedRoute calls them, for an approved sender.
extension AppDelegate {
    /// Handles thaw://proxy-press?bundle=X, AXPresses a hosted menu bar item
    /// by owner bundle, materializing it even when the host has parked it.
    func handleProxyPressRequest(bundle: String, sender: String) {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first else {
            appState.diagLog.warning("proxy-press: \(bundle) is not running")
            return
        }
        let pid = app.processIdentifier
        let state = appState
        appState.diagLog.info("proxy-press: pressing hosted item for \(bundle) (pid \(pid)) for sender \(sender)")
        Task {
            let pressed = await MenuBarAXQueries.pressHostedItem(sourcePID: pid)
            await MainActor.run {
                if pressed {
                    state.diagLog.info("proxy-press: pressed \(bundle)'s hosted item")
                } else {
                    state.diagLog.error("proxy-press: could not press \(bundle)'s hosted item")
                }
            }
        }
    }

    /// Writes the item dump for an approved sender and returns its path only to a callback that sender handles.
    func handleDumpItemsRequest(callback requested: String?, sender: SettingsURISender) {
        let callback = ItemEnumerationDump.deliverableCallback(requested) { CallbackRecipient.application(for: $0, sender: sender) }
        if requested != nil, callback == nil {
            appState.diagLog.warning("dump-items: refusing callback that \(sender.bundleIdentifier)'s own app does not handle")
        }
        guard let fileURL = ItemEnumerationDump.run(), let callback else {
            return
        }
        ItemEnumerationDump.respond(fileURL: fileURL, callback: callback.components, app: callback.app)
    }

    /// Runs a gated request that takes no parameters: thaw://toggle-thawbar, or thaw://capture-hidden-items.
    func handleParameterlessRequest(_ route: SettingsURIRoute, sender: String) {
        if case let .captureHiddenItems(retakingAll, delay) = route {
            handleCaptureHiddenItemsRequest(retakingAll: retakingAll, delay: delay, sender: sender)
        } else {
            // It saves the active display's Thaw Bar setting, so it answers to the same gate as set and toggle.
            HotkeyAction.enableThawBar.perform(appState: appState)
        }
    }

    /// Handles thaw://capture-hidden-items: the capture the button in Layout runs, after delay seconds, so
    /// the sender can bring another app to the front first. No Thaw window has to be open: the pass holds
    /// its own allowance to capture, or every picture would be refused after the items were revealed.
    private func handleCaptureHiddenItemsRequest(retakingAll: Bool, delay: TimeInterval, sender: String) {
        let state = appState
        state.diagLog.info("capture-hidden-items: capturing for sender \(sender) in \(delay) s (retaking all: \(retakingAll))")
        Task {
            try? await Task.sleep(for: .seconds(delay))
            state.navigationState.beginBackgroundCapture()
            defer { state.navigationState.endBackgroundCapture() }
            guard let result = await state.imageCache.captureHiddenItems(retakingAll: retakingAll) else {
                state.diagLog.warning("capture-hidden-items: no capture could run")
                return
            }
            guard !result.barIsFull else {
                state.diagLog.warning("capture-hidden-items: the menu bar is full, so nothing was revealed")
                return
            }
            state.diagLog.info(
                "capture-hidden-items: captured \(result.captured) of \(result.total), kept \(result.kept), no new picture for \(result.missing)"
            )
        }
    }
}
