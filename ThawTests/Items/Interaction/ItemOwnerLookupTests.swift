//
//  ItemOwnerLookupTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreGraphics
import Foundation
import MenuBarModel
import Testing
@testable import Thaw

/// A click is aimed at the item's owning process, so an item listed without one needs it found by bundle ID.
@Suite("Item owner lookup")
struct ItemOwnerLookupTests {
    private func item(_ namespace: MenuBarItemTag.Namespace, owner: pid_t, source: pid_t? = nil) -> MenuBarItem {
        ItemsFixture.item(
            "Item-0", tag: MenuBarItemTag(namespace: namespace, title: "Item-0", windowID: 7, instanceIndex: 0),
            x: 900, y: 4, windowID: 7, ownerPID: owner, sourcePID: source, titled: false
        )
    }

    private let lulu = MenuBarItemTag.Namespace.string("com.objective-see.lulu.app")

    @Test("An item with an owner keeps it, and the running apps are never asked")
    func knownOwnerIsKept() {
        var asked = false
        let pid = ItemOwnerLookup.pid(for: item(lulu, owner: 300, source: 412)) { _ in
            asked = true
            return [999]
        }
        #expect(pid == 412)
        #expect(!asked)
    }

    @Test("An item listed with no owner takes the one running app its bundle ID names")
    func unownedItemFindsItsApp() {
        var askedFor: String?
        let pid = ItemOwnerLookup.pid(for: item(lulu, owner: 0)) { bundleID in
            askedFor = bundleID
            return [812]
        }
        #expect(pid == 812)
        #expect(askedFor == "com.objective-see.lulu.app")
    }

    @Test("No running app, or two of them, leaves the item without an owner")
    func noSingleAppLeavesItUnowned() {
        #expect(ItemOwnerLookup.pid(for: item(lulu, owner: 0)) { _ in [] } == 0)
        #expect(ItemOwnerLookup.pid(for: item(lulu, owner: 0)) { _ in [812, 813] } == 0)
        let absent = item(.string("com.example.not-running"), owner: 0)
        #expect(ItemOwnerLookup.pid(for: absent) == 0)
        #expect(ItemOwnerLookup.resolving(absent).ownerPID == 0)
    }

    @Test("Of two copies the one with the menu bar item owns it, and while it is hidden the one without a Dock icon")
    func twoCopiesOfOneApp() {
        func owners(_ copies: (pid: pid_t, items: Bool, accessory: Bool)...) -> [pid_t] {
            ItemOwnerLookup.itemOwners(among: copies.map { .init(pid: $0.pid, hasMenuBarItems: $0.items, isAccessory: $0.accessory) })
        }
        // An app and its settings copy, hidden and then shown.
        #expect(owners((39508, false, true), (39518, false, false)) == [39508])
        #expect(owners((39508, true, true), (39518, false, false)) == [39508])
        // Publishing the item beats the Dock icon.
        #expect(owners((1, true, false), (2, false, true)) == [1])
        // Nothing tells these apart.
        #expect(owners((1, false, true), (2, false, true)) == [1, 2])
        #expect(owners((1, true, true), (2, true, true)) == [1, 2])
    }

    @Test("Copies of one app are each asked for menu bar items, and the one that has them owns the item")
    func copiesAreAskedForItems() {
        let copies = [
            StubApplication(pid: 41, bundleID: "com.example.app", name: "App"),
            StubApplication(pid: 42, bundleID: "com.example.app", name: "App", policy: .accessory),
        ]
        var asked = [pid_t]()
        let owners = ItemOwnerLookup.itemOwnerPIDs(forBundleID: "com.example.app", copies: { _ in copies }, menuBarItemCount: {
            asked.append($0)
            return $0 == 41 ? 1 : 0
        })
        #expect(owners == [41])
        #expect(asked == [41, 42])

        for unread: pid_t in [41, 42] {
            let unclear = ItemOwnerLookup.itemOwnerPIDs(forBundleID: "com.example.app", copies: { _ in copies }, menuBarItemCount: {
                $0 == unread ? nil : 1
            })
            #expect(unclear == [41, 42], "a copy that can't be read may own the item")
        }
    }

    @Test("A bar without children is empty, a failed read is no answer, and a process that is gone never has items")
    func countsOnlyWhatWasRead() {
        #expect(ItemOwnerLookup.menuBarItemCount(.success, children: 2) == 2)
        #expect(ItemOwnerLookup.menuBarItemCount(.noValue, children: nil) == 0)
        #expect(ItemOwnerLookup.menuBarItemCount(.cannotComplete, children: nil) == nil)
        #expect((ItemOwnerLookup.readMenuBarItemCount(pid: .max) ?? 0) == 0)
    }

    @Test("The running apps are found by bundle ID, this one among them, and an owned item keeps its owner")
    func realLookupFindsThisProcess() throws {
        let bundleID = try #require(Bundle.main.bundleIdentifier)
        #expect(ItemOwnerLookup.runningPIDs(forBundleID: bundleID).contains(ProcessInfo.processInfo.processIdentifier))
        #expect(ItemOwnerLookup.pid(for: item(.string(bundleID), owner: 300)) == 300)
    }

    @Test("An item whose identity names no bundle ID stays without an owner")
    func noBundleIDLeavesItUnowned() {
        #expect(ItemOwnerLookup.pid(for: item(.null, owner: 0)) { _ in [812] } == 0)
    }

    @Test("An app without a bundle ID is found by its exact process name")
    func unbundledAppIsFoundByName() {
        let apps = [
            StubApplication(pid: 21, bundleID: nil, name: "StatusItemTest"),
            StubApplication(pid: 22, bundleID: nil, name: "StatusItemTest2"),
            StubApplication(pid: 23, bundleID: "com.example.other", name: "StatusItemTest"),
        ]
        #expect(ItemOwnerLookup.runningPIDs(forBundleID: "StatusItemTest", among: apps) == [21])
        #expect(ItemOwnerLookup.pid(for: item(.string("StatusItemTest"), owner: 0)) {
            ItemOwnerLookup.runningPIDs(forBundleID: $0, among: apps)
        } == 21)
    }

    @Test("Two programs of one name stay ambiguous, though only one has no Dock icon")
    func sameNameIsNotOneApp() {
        let apps = [
            StubApplication(pid: 31, bundleID: nil, name: "helper", policy: .accessory),
            StubApplication(pid: 32, bundleID: nil, name: "helper"),
        ]
        #expect(ItemOwnerLookup.runningPIDs(forBundleID: "helper", among: apps) == [31, 32])
        #expect(ItemOwnerLookup.pid(for: item(.string("helper"), owner: 0)) {
            ItemOwnerLookup.runningPIDs(forBundleID: $0, among: apps)
        } == 0)
    }

    @MainActor
    @Test("A hidden item stays while its app without a bundle ID runs, and goes when it quits")
    func unbundledAppKeepsItsHiddenItem() {
        var cache = MenuBarItemCache(displayID: nil)
        cache[.hidden] = [item(.string("StatusItemTest"), owner: 0)]
        let running = [
            StubApplication(pid: 21, bundleID: nil, name: "StatusItemTest"),
            StubApplication(pid: 23, bundleID: "com.example.other", name: "Other"),
        ].itemOwnerNames

        #expect(running == ["StatusItemTest", "com.example.other"])
        #expect(cache.retainingRunningOwners(processIDs: [21, 23], bundleIdentifiers: running)[.hidden].count == 1)
        #expect(cache.retainingRunningOwners(processIDs: [23], bundleIdentifiers: ["com.example.other"])[.hidden].isEmpty)
    }

    // MARK: resolving

    @Test("An item listed with no owner gets its app's process as owner and source")
    func resolvingFillsTheProcess() {
        // Backblaze, opened from the Thaw Bar before Thaw had seen it this session.
        let resolved = ItemOwnerLookup.resolving(item(lulu, owner: 0)) { _ in [1033] }

        #expect(resolved.ownerPID == 1033)
        #expect(resolved.sourcePID == 1033)
        #expect(resolved.reactionPIDs == [1033])
        #expect(resolved.tag == item(lulu, owner: 0).tag)
        #expect(resolved.bounds == item(lulu, owner: 0).bounds)
    }

    @Test("A hosted item missing only its source keeps MenuBarAgent as owner")
    func resolvingKeepsTheHost() {
        let resolved = ItemOwnerLookup.resolving(item(lulu, owner: 786, source: 0)) { _ in [1033] }

        #expect(resolved.ownerPID == 786)
        #expect(resolved.sourcePID == 1033)
    }

    @Test("An item with a process, or whose app can't be told apart, is left as it is")
    func resolvingLeavesTheRest() {
        var asked = false
        let owned = ItemOwnerLookup.resolving(item(lulu, owner: 300, source: 412)) { _ in
            asked = true
            return [999]
        }
        #expect(owned.ownerPID == 300 && owned.sourcePID == 412)
        #expect(!asked)

        let ambiguous = ItemOwnerLookup.resolving(item(lulu, owner: 0)) { _ in [812, 813] }
        #expect(ambiguous.ownerPID == 0 && ambiguous.sourcePID == nil)
    }
}

private final class StubApplication: NSRunningApplication, @unchecked Sendable {
    private let pid: pid_t
    private let bundleID: String?
    private let name: String
    private let policy: NSApplication.ActivationPolicy

    init(pid: pid_t, bundleID: String?, name: String, policy: NSApplication.ActivationPolicy = .regular) {
        self.policy = policy
        self.pid = pid
        self.bundleID = bundleID
        self.name = name
    }

    override var processIdentifier: pid_t { pid }
    override var bundleIdentifier: String? { bundleID }
    override var localizedName: String? { name }
    override var activationPolicy: NSApplication.ActivationPolicy { policy }
}
