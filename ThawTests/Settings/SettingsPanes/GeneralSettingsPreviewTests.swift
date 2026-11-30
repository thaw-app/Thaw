//
//  GeneralSettingsPreviewTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

#if DEBUG
    import Testing
    @testable import Thaw

    @MainActor
    @Suite("General settings previews")
    struct GeneralSettingsPreviewTests {
        @Test("The preview login item starts with the value it was given")
        func loginItemReadsItsValue() async {
            let setting = GeneralPreviewSettings.launchAtLogin(.init(isEnabled: true))

            await setting.refresh()

            #expect(setting.isLoaded)
            #expect(setting.isEnabled)
        }

        @Test("Turning the preview login item on and off is kept in the item, not the system")
        func loginItemKeepsChanges() async {
            let item = GeneralPreviewSettings.LoginItem(isEnabled: false)
            let setting = GeneralPreviewSettings.launchAtLogin(item)
            await setting.refresh()

            await setting.setEnabled(true)
            #expect(item.isEnabled)
            #expect(setting.isEnabled)

            await setting.setEnabled(false)
            #expect(!item.isEnabled)
            #expect(!setting.isEnabled)
        }
    }
#endif
