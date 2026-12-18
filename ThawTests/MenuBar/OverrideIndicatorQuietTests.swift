//
//  OverrideIndicatorQuietTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@Suite("Override indicator quiet")
struct OverrideIndicatorQuietTests {
    @Test("Candidates not on the list are appended, in order, and reported")
    func switchedOffAppends() {
        let result = OverrideIndicatorQuiet.switchedOff(current: ["b.app", "a.app"], candidates: ["c.app", "a.app", "d.app"])
        #expect(result.list == ["b.app", "a.app", "c.app", "d.app"])
        #expect(result.added == ["c.app", "d.app"])
    }

    @Test("Nothing to add leaves the list as it is")
    func switchedOffUnchanged() {
        let result = OverrideIndicatorQuiet.switchedOff(current: ["a.app"], candidates: ["a.app"])
        #expect(result.list == ["a.app"])
        #expect(result.added.isEmpty)
    }

    @Test("Restoring removes only what was added")
    func restoredRemovesAdded() {
        #expect(OverrideIndicatorQuiet.restored(current: ["user.app", "added.app", "other.app"], added: ["added.app"]) == ["user.app", "other.app"])
    }

    @Test("A pass writes the missing apps and journals them; restoring takes them back out")
    @MainActor
    func passAndRestore() async throws {
        let name = ScratchDefaults.name("OverrideIndicatorQuietTests")
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { ScratchDefaults.remove(name) }
        let list = Box(["user.app"])
        let candidates = Box<Set<String>>(["user.app", "new.app"])
        let quieter = OverrideIndicatorQuieter(
            defaults: defaults,
            readList: { list.value },
            writeList: { list.value = $0; return true },
            candidates: { candidates.value }
        )
        #expect(await quieter.pass() == 1)
        #expect(list.value == ["user.app", "new.app"])
        #expect(quieter.journal == ["new.app"])

        candidates.value.insert("later.app")
        #expect(await quieter.pass() == 1)
        #expect(list.value == ["user.app", "new.app", "later.app"])
        #expect(quieter.journal == ["later.app", "new.app"])

        #expect(await quieter.restore() == 2)
        #expect(list.value == ["user.app"])
        #expect(quieter.journal.isEmpty)
    }

    @Test("A change notification for the list this quieter wrote is its own echo; any other list is a flip")
    @MainActor
    func echoOfOwnWrite() async throws {
        let name = ScratchDefaults.name("OverrideIndicatorQuietTests")
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { ScratchDefaults.remove(name) }
        let list = Box<[String]>([])
        let quieter = OverrideIndicatorQuieter(
            defaults: defaults,
            readList: { list.value },
            writeList: { list.value = $0; return true },
            candidates: { ["a.app"] }
        )
        #expect(quieter.isEchoOfOwnWrite() == false)
        quieter.start()
        #expect(await quieter.pass() >= 0)
        #expect(quieter.isEchoOfOwnWrite() == true)
        list.value = []
        #expect(quieter.isEchoOfOwnWrite() == false)
        quieter.stop(restoring: false)
    }

    @Test("The indicator's items are known by the agent's bundle identifier")
    func indicatorItem() {
        #expect(OverrideIndicatorQuiet.isIndicatorItem(namespace: "com.apple.accessibility.AXVisualSupportAgent", bundleIdentifier: nil))
        #expect(OverrideIndicatorQuiet.isIndicatorItem(namespace: "null", bundleIdentifier: "com.apple.accessibility.AXVisualSupportAgent"))
        #expect(!OverrideIndicatorQuiet.isIndicatorItem(namespace: "com.example.app", bundleIdentifier: "com.example.app"))
    }

    @Test("A write that fails journals nothing")
    @MainActor
    func failedWriteJournalsNothing() async throws {
        let name = ScratchDefaults.name("OverrideIndicatorQuietTests")
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { ScratchDefaults.remove(name) }
        let quieter = OverrideIndicatorQuieter(defaults: defaults, readList: { [] }, writeList: { _ in false }, candidates: { ["a.app"] })
        #expect(await quieter.pass() == 0)
        #expect(quieter.journal.isEmpty)
    }

    /// A value the test's closures can change.
    private final class Box<Value>: @unchecked Sendable {
        var value: Value
        init(_ value: Value) { self.value = value }
    }
}
