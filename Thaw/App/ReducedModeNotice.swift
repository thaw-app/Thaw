//
//  ReducedModeNotice.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Tells the people who ran Thaw in Reduced mode, once, that Punkto replaced it.
@MainActor
enum ReducedModeNotice {
    /// Set when the mode was chosen from Troubleshooting, to keep it with Accessibility granted.
    static let keptWithAccessibilityKey = "ReducedModeKeptWithAccessibility"

    /// Whether Reduced mode would have run at this launch. Clears the choice, so it answers true once.
    /// A choice made in setup gave way to the full app once access was granted, but stayed saved.
    static func takeChoice(accessIsMissing: Bool) -> Bool {
        let isChosen = Defaults.bool(forKey: .reducedModeChosen)
        let isKept = Defaults.store.bool(forKey: keptWithAccessibilityKey)
        Defaults.removeObject(forKey: .reducedModeChosen)
        Defaults.store.removeObject(forKey: keptWithAccessibilityKey)
        return isKept || (isChosen && accessIsMissing)
    }

    /// Returns false when the person chose Punkto and Thaw is quitting.
    static func showIfNeeded(
        accessIsMissing: Bool,
        ask: (NSAlert) -> NSApplication.ModalResponse = { alert in
            NSApp.activate()
            return alert.runModal()
        },
        switchToPunkto: () -> Void = {
            NSWorkspace.shared.open(Constants.punktoURL)
            ApplicationTermination.request()
        }
    ) -> Bool {
        guard takeChoice(accessIsMissing: accessIsMissing) else { return true }
        let alert = NSAlert()
        alert.messageText = String(localized: "Reduced mode has moved to Punkto")
        alert.informativeText = String(
            localized: "Punkto is a small, separate app that hides menu bar items, and it can bring over the apps you chose. You can also keep using \(Constants.displayName), which needs Accessibility."
        )
        alert.addButton(withTitle: String(localized: "Get Punkto"))
        alert.addButton(withTitle: String(localized: "Continue with \(Constants.displayName)"))
        guard ask(alert) == .alertFirstButtonReturn else { return true }
        switchToPunkto()
        return false
    }
}
