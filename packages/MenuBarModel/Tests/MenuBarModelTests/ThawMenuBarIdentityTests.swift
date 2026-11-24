//
//  ThawMenuBarIdentityTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import MenuBarModel
import Testing

@Suite("Thaw's family of bundles")
struct ThawMenuBarIdentityTests {
    @Test("Thaw, its helpers and its modules belong; look-alike IDs don't")
    func familyMembership() {
        let thaw = "com.stonerl.Thaw.debug"
        #expect(ThawMenuBarIdentity.isFamily(thaw, of: thaw))
        #expect(ThawMenuBarIdentity.isFamily("com.stonerl.Thaw.debug.extra.space", of: thaw))
        #expect(ThawMenuBarIdentity.isFamily("com.stonerl.Thaw.debug.module.widgets", of: thaw))
        #expect(!ThawMenuBarIdentity.isFamily("com.stonerl.ThawLike", of: "com.stonerl.Thaw"))
        #expect(!ThawMenuBarIdentity.isFamily("com.stonerl.Thaw", of: thaw))
    }
}
