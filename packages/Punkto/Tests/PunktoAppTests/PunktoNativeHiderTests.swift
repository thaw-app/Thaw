//
//  PunktoNativeHiderTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import PlatformRuntimeKit
@testable import PunktoApp
import Testing

@MainActor
struct PunktoNativeHiderTests {
    private let indicator = "com.apple.accessibility.AXVisualSupportAgent"

    private final class FakeStore: PunktoNativeStore {
        var addsRecordOnFirstPass = false
        var switchesOn: Set<String> = []
        var checksFail = false
        var passError: (any Error)?
        private(set) var passes: [Set<String>] = []
        private(set) var checks: [Set<String>] = []
        private(set) var lastPassAddedRecords = false

        func reconcile(hiddenBundleIDs: Set<String>) throws {
            lastPassAddedRecords = passes.isEmpty && addsRecordOnFirstPass
            passes.append(hiddenBundleIDs)
            if let passError { throw passError }
        }

        func switchOnAgain(shownBundleIDs: Set<String>) throws -> [String] {
            checks.append(shownBundleIDs)
            if checksFail { throw CocoaError(.fileReadNoPermission) }
            return shownBundleIDs.intersection(switchesOn).sorted()
        }
    }

    private func hider(
        _ store: FakeStore,
        switchOffDelay: Duration = .milliseconds(1),
        iconCheckInterval: Duration = .seconds(60)
    ) -> PunktoNativeHider {
        PunktoNativeHider(store: { store }, switchOffDelay: switchOffDelay, iconCheckInterval: iconCheckInterval, drawnIcons: { $0 })
    }

    private func waitUntil(_ condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test
    func `the one Apple app the list offers is the Protection Override indicator's`() {
        let apps = [indicator, "com.apple.Safari", "com.example.app"]
        #expect(apps.map(PunktoInventory.isWithheldAppleApp) == [false, true, false])
    }

    @Test
    func `a record the kit added is written again, which switches it off`() async {
        let store = FakeStore()
        store.addsRecordOnFirstPass = true
        let hider = hider(store)

        hider.apply(hiding: [indicator])
        await waitUntil { store.passes.count == 2 }
        #expect(store.passes == [[indicator], [indicator]])
    }

    @Test
    func `releasing Native drops the pending write, so Full's result stands`() async throws {
        let store = FakeStore()
        store.addsRecordOnFirstPass = true
        let hider = hider(store, switchOffDelay: .milliseconds(20))
        var reports = 0
        hider.didWrite = { _ in reports += 1 }

        hider.apply(hiding: [indicator])
        hider.apply(hiding: [])
        try await Task.sleep(for: .milliseconds(80))
        #expect(store.passes == [[indicator], []])
        #expect(reports == 2)
    }

    @Test
    func `a check that can't read the app list stops until the next write`() async throws {
        let store = FakeStore()
        store.checksFail = true
        let hider = hider(store, iconCheckInterval: .milliseconds(1))

        hider.apply(hiding: [indicator])
        await waitUntil { !store.checks.isEmpty }
        try await Task.sleep(for: .milliseconds(30))
        #expect(store.checks.count == 1)

        hider.apply(hiding: [indicator])
        await waitUntil { store.checks.count == 2 }
        #expect(store.checks.count == 2)
    }

    @Test
    func `an icon back on the bar is switched on and written again, and the check stops once nothing it covers is hidden`() async throws {
        let store = FakeStore()
        store.switchesOn = [indicator]
        let hider = hider(store, iconCheckInterval: .milliseconds(1))

        hider.apply(hiding: [indicator, "com.example.app"])
        await waitUntil { store.passes.count >= 2 }
        #expect(store.checks.first == [indicator], "only apps with an added record are checked")
        #expect(store.passes.count >= 2)

        hider.apply(hiding: ["com.example.app"])
        let checks = store.checks.count
        try await Task.sleep(for: .milliseconds(30))
        #expect(store.checks.count == checks)
    }

    @Test(arguments: [
        NativeAppHidingShortfall(unlistedBundleIDs: [], leftAloneBundleIDs: ["com.example.other"]),
        NativeAppVisibilityStoreError.untrackedApplications(["com.example.other"]),
    ] as [any Error])
    func `another app that can't be hidden doesn't stop an open`(error: any Error) throws {
        let store = FakeStore()
        let hider = hider(store)
        hider.apply(hiding: ["com.example.app", "com.example.other"])
        store.passError = error

        try hider.showForOpening("com.example.app")
        #expect(store.passes.last == ["com.example.other"])
    }

    @Test(arguments: [
        (NativeAppVisibilityStoreError.untrackedApplications(["com.example.other"]), true),
        (NativeAppVisibilityStoreError.preferencesChangedExternally, false),
    ])
    func `an app Control Center has no record of isn't reported as a failed write`(error: NativeAppVisibilityStoreError, succeeds: Bool) {
        let store = FakeStore()
        store.passError = error
        #expect(hider(store).apply(hiding: ["com.example.app", "com.example.other"]) == succeeds)
    }

    @Test
    func `an app list that can't be written stops an open`() {
        let store = FakeStore()
        let hider = hider(store)
        hider.apply(hiding: ["com.example.app"])
        store.passError = NativeAppVisibilityStoreError.preferencesUnavailable

        #expect(throws: NativeAppVisibilityStoreError.self) { try hider.showForOpening("com.example.app") }
    }

    @Test
    func `an open presses its app and hides it again when another app can't be hidden`() async {
        let store = FakeStore()
        let hider = hider(store)
        hider.apply(hiding: ["com.example.app", "com.example.other"])
        store.passError = NativeAppHidingShortfall(unlistedBundleIDs: [], leftAloneBundleIDs: ["com.example.other"])
        var hiddenAtPress: Set<String>?
        let opener = PunktoItemOpener(environment: .init(
            reveal: { _ in },
            conceal: { _ in },
            switchOn: { try hider.showForOpening($0) },
            switchOff: { hider.endOpening($0) },
            pid: { _, _ in 42 },
            noteOpenMenus: {},
            waitUntilDrawn: { _, _ in true },
            findItem: { _ in nil },
            press: { _, _, _ in
                hiddenAtPress = store.passes.last
                return true
            },
            waitForMenuToClose: { _, _ in },
            sleep: { _ in }
        ))

        let entry = PunktoHiddenItem(id: "punkto-app:com.example.app", bundleID: "com.example.app", name: "App", method: .native, item: nil)
        #expect(await opener.open(entry))
        #expect(hiddenAtPress == ["com.example.other"])
        #expect(store.passes.last == ["com.example.app", "com.example.other"])
    }
}
