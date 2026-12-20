//
//  ProfileRowAndPreviewTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw

/// The Profiles list row and the profile preview, drawn in the states the Profiles page tests don't reach.
@MainActor
@Suite("Profile row and preview states", .serialized, .scratchDefaults)
struct ProfileRowAndPreviewTests {
    private static let rowSize = CGSize(width: 560, height: 60)
    private static let previewSize = CGSize(width: 420, height: 600)
    private static let itemNamespace = "com.example.thawtests.preview"
    private static let itemIdentifier = "\(itemNamespace):Wide"
    /// No desktop picture to load, so every drawing of the bar is the same.
    private static let display = WorkshopDisplay(id: nil, barHeight: 24)

    /// Draws the view and returns its pixels once it has put something on screen.
    private func drawn(_ render: OffscreenRender<some View>) async throws -> Data {
        guard let pixels = await render.pixels(until: { $0.contains { $0 != 0 } }) else {
            Issue.record("the view draws something")
            return try render.pixels()
        }
        return pixels
    }

    private func row(isActive: Bool = false, isEditing: Bool = false) -> OffscreenRender<some View> {
        let profile = ProfileMetadata(id: UUID(), name: "Work", createdAt: Date(), modifiedAt: Date())
        let view = ProfileListRow(
            profile: profile,
            isSelected: false,
            showsFocus: false,
            isActive: isActive,
            isApplying: false,
            isEditing: isEditing,
            editingName: .constant("Work"),
            select: {},
            apply: {},
            commitRename: {}
        ) {
            EmptyView()
        }
        return OffscreenRender(view.frame(width: Self.rowSize.width, height: Self.rowSize.height), size: Self.rowSize)
    }

    private func preview(
        order: [String: [String]] = ["visible": [Self.itemIdentifier]],
        diff: ProfileLayoutDiff? = nil,
        liveImages: [String: MenuBarItemDisplayImage] = [:],
        appState: AppState = AppState()
    ) throws -> OffscreenRender<AnyView> {
        var profile = try JSONDecoder().decode(Profile.self, from: Data(#"{"name": "Preview"}"#.utf8))
        profile.menuBarLayout.itemOrder = order
        let view = ProfilePreviewView(profile: profile, diff: diff, liveImages: liveImages, isInline: true, display: Self.display)
        return OffscreenRender(settingsPage: view, appState: appState, size: Self.previewSize)
    }

    /// A solid icon as wide as asked and, unless told otherwise, as tall as a menu bar glyph.
    private static func solidIcon(width: CGFloat, height: CGFloat = 18) -> NSImage {
        NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            NSColor.black.setFill()
            rect.fill()
            return true
        }
    }

    @Test("A row draws differently when it is the active profile or is being renamed")
    func rowStates() async throws {
        let idle = try await drawn(row())
        let active = try await drawn(row(isActive: true))
        let editing = try await drawn(row(isEditing: true))
        #expect(idle != active, "the active row says Active where the idle one offers Apply")
        #expect(idle != editing, "renaming swaps the name for a text field and a Done button")
        #expect(active != editing)
    }

    @Test("The profile's bar draws its items on the bar now, each as wide as its picture, in the sections holding any")
    func stageBar() {
        let item = { (id: String) in ProfilePreviewModel.Item(id: id, bundleID: Self.itemNamespace, title: id) }
        let clock = "\(Self.itemNamespace):Clock", gone = "\(Self.itemNamespace):Gone"
        let sections = [
            ProfilePreviewModel.Section(key: "visible", items: [item(clock)]),
            ProfilePreviewModel.Section(key: "hidden", items: [item(Self.itemIdentifier), item(gone)]),
            ProfilePreviewModel.Section(key: "alwaysHidden", items: []),
        ]
        let images: [String: MenuBarItemDisplayImage] = [
            MenuBarItemTag.canonicalPersistentIdentifier(clock): .icon(Self.solidIcon(width: 40)),
            MenuBarItemTag.canonicalPersistentIdentifier(Self.itemIdentifier): .icon(Self.solidIcon(width: 600)),
        ]
        let bar = ProfileMenuBarStage.bar(for: sections, liveImages: images, barHeight: 24, stageWidth: 400)
        #expect(bar.sections == [.hidden, .visible], "an empty Always Hidden isn't drawn")
        #expect(bar.entries.map(\.id) == [Self.itemIdentifier, clock], "an item not on the bar now isn't drawn")
        #expect(bar.entries.map(\.width) == [WorkshopBar.widestItem, 40])

        let noneOnBar = ProfileMenuBarStage.bar(for: [sections[1]], liveImages: [:], barHeight: 24, stageWidth: 400)
        #expect(noneOnBar.sections.isEmpty, "a hidden section none of whose items are on the bar isn't drawn")
    }

    @Test("An older profile's bundle ID stands for that app's items on the bar now")
    func stageResolvesAppIDs() {
        let status = MenuBarItemTag.canonicalPersistentIdentifier("\(Self.itemNamespace):Status")
        let images: [String: MenuBarItemDisplayImage] = [
            status: .icon(Self.solidIcon(width: 18)),
            "com.example.thawtests.other:Thing": .icon(Self.solidIcon(width: 18)),
        ]
        let app = ProfilePreviewModel.Item(id: Self.itemNamespace, bundleID: Self.itemNamespace, title: "Preview")
        let sections = ProfileMenuBarStage.resolvingAppIDs([.init(key: "visible", items: [app])], in: images)
        #expect(sections.flatMap(\.items) == [.init(id: status, bundleID: Self.itemNamespace, title: "Preview")])

        let listed = ProfilePreviewModel.Item(id: status, bundleID: Self.itemNamespace, title: "Preview")
        let both = ProfileMenuBarStage.resolvingAppIDs(
            [.init(key: "visible", items: [app, app]), .init(key: "hidden", items: [listed])],
            in: images
        )
        #expect(both.map(\.items) == [[], [listed]], "an item listed by itself isn't drawn again for its app's bundle ID")
    }

    @Test("The profile's bar names the sections that hold items, and each item")
    func stageNamesSectionsAndItems() async throws {
        let clock = "\(Self.itemNamespace):Clock"
        let images: [String: MenuBarItemDisplayImage] = Dictionary(uniqueKeysWithValues: [clock, Self.itemIdentifier].map {
            (MenuBarItemTag.canonicalPersistentIdentifier($0), .icon(Self.solidIcon(width: 18)))
        })
        let page = try preview(order: ["visible": [clock], "hidden": [Self.itemIdentifier]], liveImages: images)
        let texts = await page.texts(once: "Hidden")
        #expect(texts.contains("Visible") && texts.contains("Hidden"))
        #expect(!texts.contains("Always Hidden"))
        #expect(texts.contains { $0.contains("Clock") } && texts.contains { $0.contains("Wide") })
    }

    @Test("A profile with none of its items on the bar now says so")
    func stageWithNothingOnTheBar() async throws {
        let texts = await (try preview()).texts(once: "No items")
        #expect(texts.contains("No items"))
    }

    @Test("A change shows the item's live picture, and a wide picture is held to the width limit")
    func livePicturesDraw() async throws {
        let key = MenuBarItemTag.canonicalPersistentIdentifier(Self.itemIdentifier)
        var moved = ProfileLayoutDiff()
        moved.moves = [ProfileLayoutDiff.Move(item: .init(id: Self.itemIdentifier, bundleID: Self.itemNamespace, title: "Wide"), from: "visible", to: "hidden")]
        let appState = AppState()
        // The bar holds nothing, so only the change draws the picture.
        let change = { (images: [String: MenuBarItemDisplayImage]) in
            try self.preview(order: [:], diff: moved, liveImages: images, appState: appState)
        }
        let none = try await drawn(change([:]))
        let wide = try await drawn(change([key: .icon(Self.solidIcon(width: 300))]))
        let narrow = try await drawn(change([key: .icon(Self.solidIcon(width: 16))]))
        // A 300 by 18 picture is held to 40 points wide, which scales its height to 2.4.
        let atTheLimit = try await drawn(change([key: .icon(Self.solidIcon(width: 40, height: 2.4))]))
        #expect(wide != none, "a live picture replaces the placeholder")
        #expect(narrow != none)
        #expect(wide == atTheLimit, "the wide picture is drawn at the width limit, no wider")
        #expect(narrow != atTheLimit, "a narrow picture keeps its own size")
    }

    @Test("A diff that reorders sections says which ones")
    func reorderedSectionsDraw() async throws {
        let item = ProfileLayoutDiff.Item(id: "com.a:A", bundleID: "com.a", title: "A")
        var moved = ProfileLayoutDiff()
        moved.moves = [ProfileLayoutDiff.Move(item: item, from: "visible", to: "hidden")]
        var reordered = moved
        reordered.reorderedSections = ["hidden", "visible"]
        let before = try await drawn(preview(diff: moved))
        let after = try await drawn(preview(diff: reordered))
        #expect(before != after, "each reordered section adds a line")
    }

    @Test("The bar's live pictures are collected for every managed item under its canonical identifier")
    func livePicturesFromTheBar() {
        let appState = AppState()
        let item = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string(Self.itemNamespace), title: "Wide", instanceIndex: 0),
            windowID: 701,
            ownerPID: 999_995,
            sourcePID: 999_995,
            bounds: CGRect(x: 1000, y: 4.5, width: 24, height: 24),
            title: "Wide",
            isOnScreen: true
        )
        #expect(ProfilePreviewModel.liveImages(in: appState).isEmpty, "an empty bar has no pictures")

        appState.itemManager.itemCache[.visible] = [item]
        let images = ProfilePreviewModel.liveImages(in: appState)
        #expect(images.count == 1)
        #expect(images[item.canonicalIdentifier] != nil)
    }

    @Test("The Thaw Bar reads on when any display or the template has it on, whatever the old global switch says")
    func thawBarStateComesFromTheDisplays() throws {
        let off = DisplayThawBarConfiguration.defaultConfiguration
        let on = off.withUseThawBar(true)
        var profile = try JSONDecoder().decode(Profile.self, from: Data(#"{"name": "Preview"}"#.utf8))
        profile.generalSettings.useThawBar = true
        profile.displayConfigurations = ["A": off, "B": off]
        #expect(!ProfilePreviewModel.usesThawBar(profile), "off on every display and in the template")

        profile.generalSettings.useThawBar = false
        profile.displayConfigurations["B"] = on
        #expect(ProfilePreviewModel.usesThawBar(profile), "on for one display")

        profile.displayConfigurations = [:]
        profile.globalDisplayConfiguration = on
        #expect(ProfilePreviewModel.usesThawBar(profile), "on in the template, which every unlisted display uses")
    }

    @Test("Items from Apple's own menu bar processes use Control Center's icon, not an app icon")
    func systemItemsUseControlCenterIcon() {
        for identifier in [
            "com.apple.controlcenter:WiFi",
            "com.apple.systemuiserver:Siri",
            "com.apple.TextInputMenuAgent:Input",
        ] {
            #expect(ProfilePreviewModel.savedItemIcon(for: identifier) == ControlCenterIcon.image, "\(identifier)")
        }
    }
}

@Suite("Profile list arrow keys")
struct ProfileListStepTests {
    private let ids = [UUID(), UUID(), UUID()]

    @Test("Up and down select the profile above or below")
    func stepsUpAndDown() {
        #expect(ProfileListStep.profile(after: ids[1], in: ids, moving: .down) == ids[2])
        #expect(ProfileListStep.profile(after: ids[1], in: ids, moving: .up) == ids[0])
    }

    @Test("The selection stays put at either end of the list")
    func stopsAtTheEnds() {
        #expect(ProfileListStep.profile(after: ids[0], in: ids, moving: .up) == nil)
        #expect(ProfileListStep.profile(after: ids[2], in: ids, moving: .down) == nil)
    }

    @Test("Left, right, no selection or a deleted profile move nothing")
    func ignoresOtherKeys() {
        #expect(ProfileListStep.profile(after: ids[1], in: ids, moving: .left) == nil)
        #expect(ProfileListStep.profile(after: ids[1], in: ids, moving: .right) == nil)
        #expect(ProfileListStep.profile(after: nil, in: ids, moving: .down) == nil)
        #expect(ProfileListStep.profile(after: UUID(), in: ids, moving: .down) == nil)
    }
}
