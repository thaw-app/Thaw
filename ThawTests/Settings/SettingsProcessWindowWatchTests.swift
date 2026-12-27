//
//  SettingsProcessWindowWatchTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Observation
import Testing
@testable import Thaw

@MainActor
@Observable
private final class FakeWindows {
    var isOpen = false
    var isWaiting = false
    var hasEnded = false
}

@Suite("Settings process window watch")
@MainActor
struct SettingsProcessWindowWatchTests {
    private let windows = FakeWindows()

    private func watch() -> Task<Void, Never> {
        let windows = windows
        let watch = SettingsProcessWindowWatch(
            isWindowOpen: { windows.isOpen },
            isWindowWaiting: { windows.isWaiting },
            pause: .milliseconds(20)
        )
        return Task {
            await watch.untilLastWindowCloses()
            windows.hasEnded = true
        }
    }

    private func staysRunning() async throws -> Bool {
        try await Task.sleep(for: .milliseconds(150))
        return !windows.hasEnded
    }

    @Test("The process ends after its last window closes, not before one has opened")
    func endsAfterLastWindow() async throws {
        let task = watch()
        defer { task.cancel() }
        #expect(try await staysRunning())
        windows.isOpen = true
        #expect(try await staysRunning())
        windows.isOpen = false
        #expect(await settingsLinkWait { windows.hasEnded })
    }

    @Test("A minimized or hidden window keeps the process until it closes")
    func waitingWindowKeepsProcess() async throws {
        windows.isOpen = true
        let task = watch()
        defer { task.cancel() }
        #expect(try await staysRunning())
        windows.isWaiting = true
        windows.isOpen = false
        #expect(try await staysRunning())
        windows.isWaiting = false
        #expect(await settingsLinkWait { windows.hasEnded })
    }
}
