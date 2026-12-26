//
//  PunktoTrustNoteTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import PunktoApp
import Testing

@MainActor
struct PunktoTrustNoteTests {
    @Test
    func `running from outside Applications goes before the note about what Punkto can access`() {
        let fake = PunktoFake()
        #expect(!fake.makeModel().needsAttention)
        fake.runsOutsideApplications = true
        #expect(fake.makeModel().needsAttention)
    }

    @Test(arguments: [
        ("/Applications/Punkto.app", false),
        ("/Applications/Utilities/Punkto.app", false),
        ("/Users/someone/Applications/Punkto.app", true),
        ("/Users/someone/Downloads/Punkto.app", true),
    ])
    func `only the main Applications folder counts as inside`(path: String, isOutside: Bool) {
        #expect(PunktoModel.isOutsideApplications(URL(filePath: path)) == isOutside)
    }
}
