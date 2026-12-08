//
//  AppDelegate+FocusTrace.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension AppDelegate {
    /// Diagnostic-only focus traces attribute self-deactivation to preceding work.
    func applicationDidBecomeActive(_: Notification) {
        appState.diagLog.debug(
            "focus-trace didBecomeActive uptime=\(ProcessInfo.processInfo.systemUptime) policy=\(NSApp.activationPolicy().rawValue)"
        )
    }

    func applicationDidResignActive(_: Notification) {
        appState.diagLog.debug(
            "focus-trace didResignActive uptime=\(ProcessInfo.processInfo.systemUptime) policy=\(NSApp.activationPolicy().rawValue) frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil") stack=\(Thread.callStackSymbols.prefix(8).joined(separator: " | "))"
        )
    }
}
