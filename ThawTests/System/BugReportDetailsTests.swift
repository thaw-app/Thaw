//
//  BugReportDetailsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@MainActor
@Suite("Bug report details", .scratchDefaults)
struct BugReportDetailsTests {
    @Test("The hiding method names the one running, and says so when it is not the one chosen", arguments: [
        (true, true, "Native"),
        (true, false, "Full (Native is chosen but is not running)"),
        (false, true, "Native (Full is chosen)"),
        (false, false, "Full"),
    ])
    func hidingMethod(chosen: Bool, running: Bool, expected: String) {
        #expect(BugReportDetails(nativeChosen: chosen, nativeRunning: running).hidingMethod == expected)
    }

    @Test("The copied text is the build's lines, then one line per fact")
    func text() {
        let details = BugReportDetails(
            nativeChosen: true,
            arrangementIsManual: true,
            visibleCount: 12,
            hiddenCount: 9,
            alwaysHiddenCount: 3,
            displayCount: 2,
            notchedDisplayCount: 1,
            grants: [.init(name: "Accessibility", isGranted: true), .init(name: "Screen Recording", isGranted: false)]
        )
        #expect(details.text(build: "Thaw 3.0.0 (1)") == """
        Thaw 3.0.0 (1)
        Hiding method: Full (Native is chosen but is not running)
        Arrangement: Manual
        Items: 12 visible, 9 hidden, 3 always hidden
        Displays: 2, 1 with a notch
        Permissions: Accessibility granted, Screen Recording not granted
        """)
        #expect(BugReportDetails().text(build: "").contains("Displays: 1, none with a notch"))
    }

    @Test("A fresh app reports Standard with no items read yet, and all four permissions")
    func fromAppState() {
        let details = BugReportDetails(appState: AppState())
        #expect(!details.nativeRunning)
        #expect(details.visibleCount + details.hiddenCount + details.alwaysHiddenCount == 0)
        #expect(details.grants.map(\.name) == ["Accessibility", "Screen Recording", "Menu Bar Layout Access", "Control Center App List"])
    }
}
