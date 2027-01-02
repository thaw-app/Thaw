//
//  ThawIconClickOptionTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("What a click on the Thaw icon does", .serialized, .scratchDefaults)
struct ThawIconClickOptionTests {
    @Test("Search on click persists, and it and swap on click turn each other off")
    func searchAndSwapExcludeEachOther() {
        let settings = VisibilitySettings()
        settings.swapOnThawIconClick = true
        settings.searchOnThawIconClick = true
        #expect(!settings.swapOnThawIconClick)

        let reloaded = VisibilitySettings()
        reloaded.loadInitialState()
        #expect(reloaded.searchOnThawIconClick)
        #expect(!reloaded.swapOnThawIconClick)

        reloaded.swapOnThawIconClick = true
        #expect(!reloaded.searchOnThawIconClick)
        #expect(!Defaults.bool(forKey: .searchOnThawIconClick))
    }

    @Test("Resetting Visibility turns search on click off")
    func resetTurnsSearchOff() {
        let settings = AppSettings()
        settings.visibility.searchOnThawIconClick = true
        settings.resetVisibility()
        #expect(!settings.visibility.searchOnThawIconClick)
        #expect(!Defaults.bool(forKey: .searchOnThawIconClick))
    }
}
