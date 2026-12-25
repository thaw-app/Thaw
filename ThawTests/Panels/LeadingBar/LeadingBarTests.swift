//
//  LeadingBarTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw

@MainActor
@Suite("Bar after the app's menus", .serialized, .scratchDefaults)
struct LeadingBarTests {
    private func fit(_ room: CGFloat, names: [CGFloat] = [50, 60], shortcuts: Int = 2) -> LeadingBarFit? {
        LeadingBarFit.best(room: room, nameWidths: names, menuWidth: 40, shortcutCount: shortcuts)
    }

    @Test("Profiles fold into a menu before a shortcut is dropped, and the last shortcuts go first")
    func foldsInOrder() throws {
        let full = try #require(fit(1000))
        #expect(full.profiles == .names)
        #expect(full.shortcutCount == 2)

        let folded = try #require(fit(full.width - 1))
        #expect(folded.profiles == .menu)
        #expect(folded.shortcutCount == 2)

        let shorter = try #require(fit(folded.width - 1))
        #expect(shorter.profiles == .menu)
        #expect(shorter.shortcutCount == 1)
        #expect(fit(30) == nil)
    }

    @Test("A menu wider than the names is never used, so the names stay when a shortcut goes")
    func menuWiderThanNames() throws {
        let narrow = try #require(LeadingBarFit.best(room: 146, nameWidths: [134], menuWidth: 148, shortcutCount: 1))
        #expect(narrow.profiles == .names)
        #expect(narrow.shortcutCount == 0)
    }

    @Test("It starts after the menus and stops before the first item on its own display")
    func placement() throws {
        let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
        let room = ThawBarMenuBarRoom(slot: 40 ... 900, coveredMenus: CGRect(x: 40, y: 0, width: 260, height: 30))
        let profile = ProfileMetadata(id: UUID(), name: "Work", createdAt: .now, modifiedAt: .now)
        let shortcut = CustomItemAction(kind: .link, target: "https://example.com")
        func find(items: [CGRect], showsProfiles: Bool = true) -> LeadingBarPlacement? {
            LeadingBarPlacement.find(
                room: room, display: display, itemFrames: items,
                contents: LeadingBarContents(isEnabled: true, showsProfiles: showsProfiles, shortcuts: [shortcut]),
                profiles: [profile], activeProfileID: profile.id
            )
        }
        let elsewhere = CGRect(x: 1310, y: 0, width: 30, height: 30)
        let open = try #require(find(items: [elsewhere]))
        #expect(open.frame == CGRect(x: 300, y: 0, width: open.fit.width, height: 30))
        #expect(open.profiles == [profile])
        #expect(open.shortcuts == [shortcut])
        #expect(find(items: [], showsProfiles: false)?.fit.profiles == LeadingBarFit.Profiles.none)
        #expect(find(items: [CGRect(x: 310, y: 0, width: 30, height: 30)]) == nil)
    }

    @Test("Its settings draw with the bar off, and with a shortcut to choose")
    func settings() {
        let store = LeadingBarStore()
        store.contents = LeadingBarContents()
        let off = NSHostingView(rootView: LeadingBarSection(store: store)).fittingSize.height
        store.contents = LeadingBarContents(isEnabled: true, shortcuts: [CustomItemAction(kind: .app)])
        let on = NSHostingView(rootView: LeadingBarSection(store: store)).fittingSize.height
        #expect(on > off)
    }

    @Test("Without profiles only shortcuts show, and with neither there is no bar")
    func withoutProfiles() {
        #expect(fit(1000, names: [])?.profiles == LeadingBarFit.Profiles.none)
        #expect(fit(1000, names: [], shortcuts: 0) == nil)
        #expect(fit(-20) == nil)
    }

    @Test("Missing fields take their defaults and an unknown shortcut is dropped")
    func decoding() throws {
        let json = #"{"isEnabled":true,"shortcuts":[{"kind":"link","target":"https://example.com"},{"kind":"other"},{"kind":"app"}]}"#
        let contents = try JSONDecoder().decode(LeadingBarContents.self, from: Data(json.utf8))
        #expect(contents.isEnabled)
        #expect(contents.showsProfiles)
        #expect(contents.shortcuts.count == 2)
        #expect(contents.runnableShortcuts.map(\.kind) == [.link])
    }

    @Test("The view is as wide as the fit promises, with names, a menu and every kind of shortcut")
    func viewWidth() throws {
        let profiles = ["Work", "A profile with a name too long to show whole"].map {
            ProfileMetadata(id: UUID(), name: $0, createdAt: .now, modifiedAt: .now)
        }
        let shortcuts = [
            CustomItemAction(kind: .app, target: "com.apple.finder"), CustomItemAction(kind: .file, target: "/"),
            CustomItemAction(kind: .link, target: "https://example.com"), CustomItemAction(kind: .shortcut, target: "Test"),
            CustomItemAction(kind: .app, target: "com.example.missing"),
        ]
        for room in [1000, 330] as [CGFloat] {
            let fit = try #require(LeadingBarFit.best(
                room: room,
                nameWidths: profiles.map { LeadingBarView.nameWidth($0.name) },
                menuWidth: LeadingBarView.menuWidth(activeName: "Work"),
                shortcutCount: shortcuts.count
            ))
            let view = LeadingBarView(
                fit: fit, profiles: profiles, activeProfileID: profiles[0].id, shortcuts: shortcuts, isBarBright: true,
                resolver: CustomItemActionResolver(), applyProfile: { _ in }, run: { _ in }
            )
            #expect(NSHostingView(rootView: view).fittingSize.width == fit.width)
        }
    }

    @Test("Shortcuts are added, changed and removed")
    func store() throws {
        let store = LeadingBarStore()
        store.contents = LeadingBarContents()
        store.addShortcut()
        var shortcut = try #require(store.contents.shortcuts.first)
        shortcut.target = "com.apple.finder"
        store.replaceShortcut(shortcut)
        #expect(LeadingBarStore().contents.runnableShortcuts == [shortcut])
        store.removeShortcut(id: shortcut.id)
        #expect(LeadingBarStore().contents.shortcuts.isEmpty)
    }
}
