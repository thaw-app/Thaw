//
//  PunktoModelTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
@testable import PunktoApp
import Testing

/// Hiding and showing: clicks, Thaw, the order, quitting and hiding again.
@MainActor
struct PunktoModelTests {
    @Test
    func `choosing an app saves it and hides it, and unchoosing it shows it`() {
        let fake = PunktoFake()
        let model = fake.makeModel()

        model.setHidden(true, for: .exampleA)
        #expect(fake.saved == ["com.example.a"])
        #expect(fake.hides.last == ["com.example.a"])
        #expect(model.isHidden(.exampleA))
        #expect(model.isHidingSomething)

        model.setHidden(false, for: .exampleA)
        #expect(fake.saved.isEmpty)
        #expect(fake.hides.last == [])
        #expect(!model.isHidingSomething)
    }

    @Test
    func `the toggle shows the hidden apps without forgetting them, then hides them again`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.b"]
        let model = fake.makeModel()
        #expect(fake.hides.last == ["com.example.b"])

        model.toggleHiding()
        #expect(model.isShowingHidden)
        #expect(fake.hides.last == [])
        #expect(fake.saved == ["com.example.b"])

        model.toggleHiding()
        #expect(fake.hides.last == ["com.example.b"])
    }

    @Test
    func `choosing an app while the others are shown hides them all again`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.b"]
        let model = fake.makeModel()
        model.toggleHiding()

        model.setHidden(true, for: .exampleA)
        #expect(!model.isShowingHidden)
        #expect(fake.hides.last == ["com.example.a", "com.example.b"])
    }

    @Test
    func `a click toggles, and a right click asks for the panel without hiding anything`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        #expect(model.clicked(secondary: false) == .toggled)
        #expect(fake.hides.last == [])
        #expect(model.clicked(secondary: false) == .toggled)
        #expect(fake.hides.last == ["com.example.a"])

        let before = fake.hides.count
        #expect(model.clicked(secondary: true) == .openPanel)
        #expect(fake.hides.count == before)
    }

    @Test
    func `a click opens the panel while no app is chosen`() {
        let fake = PunktoFake()
        let model = fake.makeModel()
        #expect(model.clicked(secondary: false) == .openPanel)
        #expect(!model.isShowingHidden)
        let hidSomething = fake.hides.contains { !$0.isEmpty }
        #expect(!hidSomething)
    }

    @Test
    func `nothing is hidden and a click opens the panel when hiding is not available`() {
        let fake = PunktoFake()
        fake.available = false
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        #expect(model.status == .hidingUnavailable)
        #expect(fake.hides.isEmpty)
        #expect(!model.isHidingSomething)
        #expect(model.clicked(secondary: false) == .openPanel)
    }

    @Test
    func `while Thaw runs Punkto hides nothing, and releases what it hid once`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        #expect(fake.hides == [["com.example.a"]])
        #expect(model.badgedApps == ["com.example.a"])

        fake.thawRunning = true
        model.refresh()
        #expect(model.status == .thawIsRunning)
        #expect(model.badgedApps.isEmpty)
        #expect(fake.hides == [["com.example.a"], []])
        // Thaw rewrites the order itself while it runs.
        #expect(!fake.calls.contains("restore"))

        // Choices made meanwhile are saved but leave the bar to Thaw.
        model.refresh()
        model.setHidden(true, for: HideableApp(bundleID: "com.example.b", name: "B"))
        #expect(fake.saved == ["com.example.a", "com.example.b"])
        #expect(fake.hides == [["com.example.a"], []])
        #expect(model.clicked(secondary: false) == .openPanel)

        fake.thawRunning = false
        model.refresh()
        #expect(fake.hides.last == ["com.example.a", "com.example.b"])
    }

    @Test
    func `the order is copied before an app is hidden and put back after it is shown`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        model.toggleHiding()
        model.toggleHiding()
        #expect(fake.calls == [
            "remember", "hide [\"com.example.a\"]",
            "hide []", "restore",
            "remember", "hide [\"com.example.a\"]",
        ])
    }

    @Test
    func `hiding one more app copies the order without restoring, and showing one restores`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        fake.calls = []

        model.setHidden(true, for: HideableApp(bundleID: "com.example.b", name: "B"))
        #expect(fake.calls == ["remember", "hide [\"com.example.a\", \"com.example.b\"]"])

        fake.calls = []
        model.setHidden(false, for: .exampleA)
        #expect(fake.calls == ["hide [\"com.example.b\"]", "restore"])
        #expect(fake.restored == [["com.example.a"]], "B is still hidden, so its row stays parked")
    }

    @Test
    func `standing aside for Thaw and quitting leave the order alone`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        fake.calls = []

        fake.thawRunning = true
        model.refresh()
        model.release()
        #expect(fake.calls == ["hide []"])
    }

    @Test
    func `starting while Thaw runs never calls the kit`() {
        let fake = PunktoFake()
        fake.thawRunning = true
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        model.release()
        #expect(fake.hides.isEmpty)
    }

    @Test
    func `quitting shows what Punkto hid, only that once, and waits for it to reach the bar`() async {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        model.release()
        model.release()
        await model.finishReleasing()
        #expect(fake.hides == [["com.example.a"], []])
        #expect(fake.calls.suffix(2) == ["hide []", "finish"])
    }

    @Test
    func `punkto toggle works like a click, and other requests change nothing`() throws {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()

        #expect(try model.handle(#require(URL(string: "punkto://toggle"))))
        #expect(fake.hides.last == [])

        let before = fake.hides.count
        #expect(try !model.handle(#require(URL(string: "punkto://hide-app?bundle=com.example.b"))))
        #expect(try !model.handle(#require(URL(string: "thaw://toggle"))))
        #expect(fake.hides.count == before)
        #expect(fake.saved == ["com.example.a"])
    }

    @Test
    func `punkto show and hide leave the apps in that state, however they were`() throws {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        let show = try #require(URL(string: "punkto://show"))
        let hide = try #require(URL(string: "punkto://hide"))

        #expect(model.handle(hide))
        #expect(fake.hides == [["com.example.a"]])

        #expect(model.handle(show))
        #expect(fake.hides.last == [])
        #expect(model.handle(show))
        #expect(fake.hides.count == 2)

        #expect(model.handle(hide))
        #expect(fake.hides.last == ["com.example.a"])
    }

    @Test
    func `shown apps hide again after the chosen delay`() async {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        model.setRehideSeconds(10)

        model.toggleHiding()
        await fake.pass(.seconds(9.75))
        #expect(model.isShowingHidden)

        await fake.pass(PunktoModel.rehideCheck)
        #expect(!model.isShowingHidden)
        #expect(fake.hides.last == ["com.example.a"])
    }

    @Test
    func `a menu open or the pointer on the bar starts the wait to hide again over`() async {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        fake.rehideSeconds = 5
        let model = fake.makeModel()

        model.toggleHiding()
        await fake.pass(.seconds(4))
        fake.menuBarInUse = true
        await fake.pass(.seconds(3))
        fake.menuBarInUse = false
        // The wait counts from the first look that finds the bar left alone, not the busy one before it.
        await fake.pass(.seconds(5))
        #expect(model.isShowingHidden)

        await fake.pass(PunktoModel.rehideCheck)
        #expect(!model.isShowingHidden)
    }

    @Test
    func `a wait from an earlier show, or one the user beat, hides nothing`() async {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        fake.rehideSeconds = 5
        let model = fake.makeModel()

        model.toggleHiding()
        model.toggleHiding()
        model.toggleHiding()
        await fake.timers.removeFirst().work()
        #expect(fake.timers.count == 1)

        model.toggleHiding()
        let before = fake.hides.count
        await fake.pass(.seconds(5))
        #expect(!model.isShowingHidden)
        #expect(fake.hides.count == before)
        #expect(fake.timers.isEmpty)
    }

    @Test
    func `a wait running when the delay is set to never hides nothing`() async {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        fake.rehideSeconds = 10
        let model = fake.makeModel()
        model.toggleHiding()

        // The panel saves the setting from its own process.
        fake.rehideSeconds = 0
        await fake.pass(.seconds(10))
        #expect(model.isShowingHidden)
        #expect(fake.timers.isEmpty)
    }

    @Test
    func `nothing hides again when the delay is never`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        model.toggleHiding()
        #expect(fake.timers.isEmpty)
    }
}
