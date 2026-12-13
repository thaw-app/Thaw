//
//  UpdateChannelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw
import ThawUI

@Suite("Update channels")
struct UpdateChannelTests {
    @Test("The updater starts with the app once the update question is answered, but not in the settings process")
    func startsAtLaunch() {
        #expect(UpdatesManager.startsAtLaunch(supportsSparkle: true, hasSeenConsent: true, isSettingsProcess: false))
        #expect(!UpdatesManager.startsAtLaunch(supportsSparkle: true, hasSeenConsent: false, isSettingsProcess: false))
        #expect(!UpdatesManager.startsAtLaunch(supportsSparkle: true, hasSeenConsent: true, isSettingsProcess: true))
        #expect(!UpdatesManager.startsAtLaunch(supportsSparkle: false, hasSeenConsent: true, isSettingsProcess: false))
    }

    @Test("A saved channel is kept, and with none saved the running build's channel is used", arguments: [
        ("stable", "3.0.1-beta.1", UpdateChannel.stable),
        ("beta", "3.0.0", .beta),
        (nil, "3.0.0", .stable),
        (nil, "3.0.1-rc.1", .beta),
        ("unknown", "3.1.0-alpha.1", .alpha),
    ] as [(String?, String, UpdateChannel)])
    func savedOrRunningChannel(saved: String?, runningVersion: String, expected: UpdateChannel) {
        #expect(UpdatesManager.channel(saved: saved, runningVersion: runningVersion) == expected)
    }

    @Test("A channel changed in the settings process checks right away; other preference changes reschedule")
    func channelChangeFromSettingsProcessChecks() {
        #expect(UpdatesManager.checksAfterStoredPreferencesChange(knownChannel: .beta, storedChannel: .alpha))
        #expect(UpdatesManager.checksAfterStoredPreferencesChange(knownChannel: .alpha, storedChannel: .beta))
        #expect(!UpdatesManager.checksAfterStoredPreferencesChange(knownChannel: .alpha, storedChannel: .alpha))
    }

    @Test("A scheduled update shows its window when Thaw is in front, or when notifications can't alert")
    func scheduledUpdateWindow() {
        #expect(UpdatesManager.showsScheduledUpdateWindow(appIsActive: true, immediateFocus: true, notificationsCanAlert: true))
        #expect(!UpdatesManager.showsScheduledUpdateWindow(appIsActive: false, immediateFocus: true, notificationsCanAlert: true))
        #expect(UpdatesManager.showsScheduledUpdateWindow(appIsActive: false, immediateFocus: false, notificationsCanAlert: false))
    }
}
