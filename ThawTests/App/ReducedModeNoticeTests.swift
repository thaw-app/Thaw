//
//  ReducedModeNoticeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

@MainActor
@Suite("Reduced mode notice", .serialized, .scratchDefaults)
struct ReducedModeNoticeTests {
    @Test("Shows once to someone whose Thaw would have run in Reduced mode", arguments: [
        (chosen: true, kept: false, accessIsMissing: true, shows: true),
        (chosen: true, kept: true, accessIsMissing: false, shows: true),
        (chosen: true, kept: false, accessIsMissing: false, shows: false),
        (chosen: false, kept: false, accessIsMissing: true, shows: false),
    ])
    func showsOnce(chosen: Bool, kept: Bool, accessIsMissing: Bool, shows: Bool) {
        Defaults.set(chosen, forKey: .reducedModeChosen)
        Defaults.store.set(kept, forKey: ReducedModeNotice.keptWithAccessibilityKey)
        #expect(ReducedModeNotice.takeChoice(accessIsMissing: accessIsMissing) == shows)
        #expect(!ReducedModeNotice.takeChoice(accessIsMissing: accessIsMissing))
    }

    @Test("Get Punkto stops the launch and Continue goes on with it, and neither is asked again", arguments: [
        (answer: NSApplication.ModalResponse.alertFirstButtonReturn, launches: false),
        (answer: .alertSecondButtonReturn, launches: true),
    ])
    func answers(answer: NSApplication.ModalResponse, launches: Bool) {
        Defaults.set(true, forKey: .reducedModeChosen)
        var buttons: [[String]] = []
        var switches = 0
        let show = {
            ReducedModeNotice.showIfNeeded(
                accessIsMissing: true,
                ask: { buttons.append($0.buttons.map(\.title)); return answer },
                switchToPunkto: { switches += 1 }
            )
        }
        #expect(show() == launches)
        #expect(show(), "the next launch goes straight on")
        #expect(buttons == [[String(localized: "Get Punkto"), String(localized: "Continue with \(Constants.displayName)")]])
        #expect(switches == (launches ? 0 : 1))
    }

    @Test("The hidden apps stay saved for Punkto, under the key it reads")
    func hiddenAppsStay() {
        Defaults.set(["com.example.app"], forKey: .reducedModeHiddenBundleIDs)
        Defaults.set(true, forKey: .reducedModeChosen)
        _ = ReducedModeNotice.takeChoice(accessIsMissing: true)
        #expect(Defaults.store.stringArray(forKey: "reducedModeHiddenBundleIDs") == ["com.example.app"])
    }
}
