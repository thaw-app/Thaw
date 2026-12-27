//
//  PunktoRefreshTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import PunktoApp
import Testing

@MainActor
struct PunktoRefreshTests {
    @Test
    func `an unrelated settings refresh does not ask the hider again`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        let revision = model.iconRevision
        model.refresh(.settings)
        fake.iconStyle = .eye
        model.refresh(.settings)

        #expect(fake.hides == [["com.example.a"]])
        #expect(model.iconRevision == revision + 2)
        #expect(model.iconStyle == .eye)
    }

    @Test
    func `changing the icon keeps temporarily shown apps visible`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        model.toggleHiding()

        fake.iconStyle = .eye
        model.refresh(.settings)

        #expect(model.isShowingHidden)
        #expect(model.iconStyle == .eye)
        #expect(fake.hides == [["com.example.a"], []])
    }

    @Test
    func `settings refresh reapplies Full hiding without Accessibility`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        fake.accessibility = false
        let model = fake.makeModel()

        fake.iconStyle = .eye
        model.refresh(.settings)

        #expect(model.iconStyle == .eye)
        #expect(fake.hides == [["com.example.a"], ["com.example.a"]])
    }

    @Test
    func `settings refresh applies after layout or Accessibility access changes`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        fake.orderFileReadable = false
        model.refresh(.settings)
        fake.accessibility = false
        model.refresh(.settings)
        fake.accessibility = true
        model.refresh(.settings)

        #expect(fake.hides.count == 4)
    }

    @Test
    func `restored Accessibility reapplies after choices were hidden without it`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        fake.accessibility = false
        model.choicesChanged()
        fake.accessibility = true
        model.refresh(.settings)

        #expect(fake.hides == Array(repeating: ["com.example.a"], count: 3))
    }

    @Test
    func `restored Accessibility reapplies after the hider fell back on its own`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        fake.needsAccessibilityReapply = true
        model.refresh(.settings)
        model.refresh(.settings)

        #expect(fake.hides == [["com.example.a"], ["com.example.a"]])
    }

    @Test
    func `a settings refresh applies a new hiding method with the same selection`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        fake.method = .native
        fake.appListAccess = true
        model.refresh(.settings)

        #expect(model.hidingMethod == .native)
        #expect(fake.hides == [["com.example.a"], ["com.example.a"]])
    }

    @Test
    func `unchanged activation scans for new items without applying hiding again`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        model.refresh(.activation)
        model.refresh(.activation)

        #expect(fake.discoveryScans == 2)
        #expect(fake.hides == [["com.example.a"]])
    }

    @Test
    func `activation after an Accessibility change reapplies hiding in full`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        fake.accessibility = false
        let model = fake.makeModel()

        fake.accessibility = true
        model.refresh(.activation)

        #expect(fake.discoveryScans == 0)
        #expect(fake.hides == [["com.example.a"], ["com.example.a"]])
    }

    @Test
    func `a regular refresh still asks the hider to read the bar again`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        model.refresh()

        #expect(fake.hides == [["com.example.a"], ["com.example.a"]])
    }
}
