//
//  PunktoPanelModelTests+Access.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import PunktoApp
import Testing

/// The grants the panel's privacy section lists, and how far each goes.
extension PunktoPanelModelTests {
    @Test(arguments: [
        (granted: true, limited: false, expected: PunktoModel.Access.granted),
        (granted: true, limited: true, expected: .granted),
        (granted: false, limited: true, expected: .limited),
        (granted: false, limited: false, expected: .missing),
    ])
    func `the Accessibility row is granted, asks for All Apps after Choose Apps, or asks for the grant`(
        state: (granted: Bool, limited: Bool, expected: PunktoModel.Access)
    ) async {
        let fake = PunktoFake()
        fake.accessibility = state.granted
        fake.accessibilityLimited = state.limited
        let model = fake.makeModel()
        await model.refreshPanel()
        #expect(model.accessibilityAccess == state.expected)
    }

    @Test
    func `the layout table row follows the file, not Control Center's list`() async {
        let fake = PunktoFake()
        fake.narrowed = true
        fake.orderFileReadable = false
        let model = fake.makeModel()
        await model.refreshPanel()
        #expect(model.layoutTableAccess == .missing)

        fake.orderFileReadable = true
        await model.refreshPanel()
        #expect(model.layoutTableAccess == .granted)
    }

    @Test
    func `only Native hiding lists Control Center's app list, missing until the user grants it`() {
        let fake = PunktoFake()
        let model = fake.makeModel()
        #expect(model.appListAccess == nil)

        model.setHidingMethod(.native)
        #expect(model.appListAccess == .missing)

        model.grantAppListAccess()
        #expect(model.appListAccess == .granted)

        model.setHidingMethod(.full)
        #expect(model.appListAccess == nil)
    }
}
