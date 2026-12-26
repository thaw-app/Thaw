//
//  PunktoOverrideIndicatorTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import PunktoEngine
import Testing

@MainActor
struct PunktoOverrideIndicatorTests {
    /// The switches and the go-ahead as macOS would keep them.
    private final class System {
        var list = ["com.example.users-own"]
        var consent = false
    }

    private let system = System()
    private let store: ScratchStore

    init() throws {
        store = try ScratchStore(install: false)
    }

    private func makeIndicator(switchesChanged: @escaping @MainActor () -> Void = {}) -> PunktoOverrideIndicator {
        let system = system
        let quieter = OverrideIndicatorQuieter(
            defaults: store.defaults,
            readList: { system.list },
            writeList: { system.list = $0; return true },
            candidates: { ["com.example.app"] },
            hasAccess: { true },
            hasConsent: { system.consent },
            writeConsent: { system.consent = $0; return true },
            rehideDelay: .zero,
            watchesSystem: false
        )
        return PunktoOverrideIndicator(defaults: store.defaults, quieter: quieter, switchesChanged: switchesChanged)
    }

    private func wait(until done: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !done(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(done())
    }

    @Test
    func `the panel's choice switches every app off, and turning it off puts the user's own list back`() async throws {
        var changes = 0
        let indicator = makeIndicator { changes += 1 }
        let system = system
        #expect(await PunktoOverrideIndicator.choose(true, in: store.defaults) { system.consent = $0; return true })
        #expect(PunktoOverrideIndicator.isOn(in: store.defaults) { system.consent })
        indicator.followSetting()
        try await wait { system.list == ["com.example.users-own", "com.example.app"] && changes > 0 }

        #expect(await PunktoOverrideIndicator.choose(false, in: store.defaults) { _ in Issue.record("only the menu bar process withdraws the go-ahead"); return true })
        indicator.followSetting()
        try await wait { system.list == ["com.example.users-own"] && !system.consent }
    }

    @Test
    func `a choice stored without the go-ahead changes nothing`() async throws {
        store.defaults.set(true, forKey: OverrideIndicatorQuieter.chosenKey)
        #expect(!PunktoOverrideIndicator.isOn(in: store.defaults) { system.consent })
        makeIndicator().followSetting()
        try await Task.sleep(for: .milliseconds(50))
        #expect(system.list == ["com.example.users-own"])
    }

    @Test
    func `turned on again before the switches are back, it keeps the go-ahead and runs`() async throws {
        let indicator = makeIndicator()
        store.defaults.set(true, forKey: OverrideIndicatorQuieter.chosenKey)
        system.consent = true
        indicator.followSetting()
        try await wait { system.list.contains("com.example.app") }

        store.defaults.set(false, forKey: OverrideIndicatorQuieter.chosenKey)
        indicator.followSetting()
        store.defaults.set(true, forKey: OverrideIndicatorQuieter.chosenKey)
        try await wait { system.list == ["com.example.users-own"] }
        try await Task.sleep(for: .milliseconds(50))
        #expect(system.consent)
        indicator.followSetting()
        try await wait { system.list.contains("com.example.app") }
    }

    @Test
    func `losing the go-ahead while it runs puts the user's own list back`() async throws {
        let indicator = makeIndicator()
        store.defaults.set(true, forKey: OverrideIndicatorQuieter.chosenKey)
        system.consent = true
        indicator.followSetting()
        try await wait { system.list.contains("com.example.app") }

        system.consent = false
        indicator.followSetting()
        try await wait { system.list == ["com.example.users-own"] }
    }

    @Test
    func `a go-ahead that can't be recorded leaves the switch off`() async {
        #expect(await !PunktoOverrideIndicator.choose(true, in: store.defaults) { _ in false })
        #expect(!store.defaults.bool(forKey: OverrideIndicatorQuieter.chosenKey))
    }
}
