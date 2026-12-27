//
//  PunktoOverrideIndicatorTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import PunktoApp
import PunktoEngine
import Testing

@MainActor
struct PunktoOverrideIndicatorSwitchTests {
    private let indicator = PunktoOverrideIndicator.bundleID

    @Test(arguments: [false, true])
    func `the switch hides the indicator, and turning it off leaves one the user had hidden before`(wasHidden: Bool) async {
        let fake = PunktoFake()
        fake.saved = wasHidden ? [indicator, "com.example.a"] : ["com.example.a"]
        let model = fake.makeModel()

        await model.setHidesOverrideIndicator(true)
        #expect(model.hidesOverrideIndicator)
        #expect(fake.saved == [indicator, "com.example.a"])

        await model.setHidesOverrideIndicator(false)
        #expect(!model.hidesOverrideIndicator)
        #expect(fake.saved.contains(indicator) == wasHidden)
        #expect(fake.saved.contains("com.example.a"))
    }

    @Test
    func `turned off while turning on is still being recorded, it stays off and nothing moves`() async {
        let fake = PunktoFake()
        let model = fake.makeModel()
        fake.whileRecordingIndicator = {
            fake.whileRecordingIndicator = nil
            await model.setHidesOverrideIndicator(false)
        }
        await model.setHidesOverrideIndicator(true)
        #expect(!model.hidesOverrideIndicator)
        #expect(!fake.movedOverrideIndicator)
        #expect(fake.saved.isEmpty)
    }

    @Test
    func `without the file the switch stays off and nothing moves`() async {
        let fake = PunktoFake()
        fake.picksIndicatorFile = false
        let model = fake.makeModel()
        await model.setHidesOverrideIndicator(true)
        #expect(!model.hidesOverrideIndicator)
        #expect(fake.saved.isEmpty)
    }
}
