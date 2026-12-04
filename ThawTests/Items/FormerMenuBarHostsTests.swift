//
//  FormerMenuBarHostsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw
@testable import ThawAXProvider

@MainActor
@Suite("Former menu bar hosts")
struct FormerMenuBarHostsTests {
    private let suites = ScratchSuites(prefix: "FormerMenuBarHostsTests")

    @Test("The former hosts are the bundles saved at the last launch, whatever their strikes")
    func formerHostsAreTheSavedKeys() throws {
        let defaults = try #require(suites.make())
        #expect(UnseenMenuBarHosts.formerHosts(in: defaults).isEmpty)

        defaults.set(["com.example.a": 0, "com.example.b": 2], forKey: UnseenMenuBarHosts.defaultsKey)

        #expect(UnseenMenuBarHosts.formerHosts(in: defaults) == ["com.example.a", "com.example.b"])
    }
}
