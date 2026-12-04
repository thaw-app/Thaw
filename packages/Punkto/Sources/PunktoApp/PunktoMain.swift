//
//  PunktoMain.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Punkto starts as a plain AppKit app: SwiftUI's App lifecycle would keep a main menu and settings
/// scene it never shows in memory. Called from the app target's main.swift.
public enum PunktoMain {
    public static func run() {
        if CommandLine.arguments.contains(PunktoAbout.argument) {
            PunktoAbout.run()
            return
        }
        if let anchor = PunktoPanelProcess.anchor(in: CommandLine.arguments) {
            PunktoPanelProcess.run(anchor: anchor)
            return
        }
        let app = NSApplication.shared
        let delegate = PunktoAppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
