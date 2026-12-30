//
//  MenuArrowTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

struct MenuArrowTests {
    @Test("The arrow between menu names points the way the language is read", arguments: [
        ("en", "→"), ("zh-Hans", "→"), ("ar", "←"), ("he", "←"),
    ])
    func followsLanguage(language: String, arrow: String) {
        #expect(Constants.menuArrow(inLanguage: language) == arrow)
    }
}
