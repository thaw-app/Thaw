//
//  IconLibraryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

/// Choosing a library icon stores what picking its file stores, in each picker's own setting.
@MainActor
@Suite("Icon library choices", .serialized, .scratchDefaults)
struct IconLibraryTests {
    private let fixtures = IconLibraryFixtures()

    /// A library with one pack holding a black glyph, which reads as a template.
    private func library() async throws -> (library: IconLibrary, icon: IconLibrary.Icon, file: Data) {
        let library = fixtures.makeLibrary()
        let folder = try fixtures.folder("Pack", files: ["star.png": IconLibraryFixtures.png(pixels: 64, color: .black)])
        _ = try await library.importFolder(folder)
        let icon = try #require(library.packs.first?.icons.first)
        return (library, icon, try Data(contentsOf: icon.url))
    }

    @Test("The library lists an import at once, another copy after reading again, and forgets a removed pack")
    func reading() async throws {
        #expect(IconLibrary.shared.directory != IconLibrary.defaultDirectory, "scratch defaults hide the user's own packs")
        let (library, icon, _) = try await library()
        #expect(library.hasIcons)
        #expect(icon.isTemplate)

        let other = IconLibrary(directory: fixtures.library)
        #expect(!other.hasIcons)
        await other.reload()
        #expect(other.packs.map(\.name) == ["Pack"])

        try await library.remove(#require(library.packs.first))
        #expect(!library.hasIcons)
    }

    @Test("A change that fails after it altered the folder is still read")
    func failedChangeIsRead() async throws {
        struct Failed: Error {}
        _ = try await library()
        let failing = IconLibrary(directory: fixtures.library) {
            try FileManager.default.removeItem(at: $0)
            throw Failed()
        }
        await failing.reload()
        let pack = try #require(failing.packs.first)
        await #expect(throws: Failed.self) { try await failing.remove(pack) }
        #expect(failing.packs.isEmpty)
    }

    @Test("Changes run one after another, so two imports of one folder make two packs")
    func changesRunInTurn() async throws {
        let library = fixtures.makeLibrary()
        let folder = try fixtures.mixedFolder()
        async let first = library.importFolder(folder)
        async let second = library.importFolder(folder)
        let added = try await [first.added, second.added]
        #expect(added == [3, 3])
        #expect(library.packs.map(\.name) == ["Glyphs", "Glyphs 2"])
    }

    @Test("A scratch store takes its icon folder with it")
    func scratchIconFolderIsRemoved() throws {
        var folder: URL?
        try ScratchDefaults.withStore(named: "IconLibraryTests") { _ in
            folder = IconLibrary.shared.directory
            try FileManager.default.createDirectory(at: IconLibrary.shared.directory, withIntermediateDirectories: true)
        }
        let removed = try #require(folder)
        #expect(!FileManager.default.fileExists(atPath: removed.path))
    }

    private struct StoredItemIcon: Decodable {
        let png: Data
        let isTemplate: Bool
    }

    private func storedItemIcon(_ image: NSImage) throws -> StoredItemIcon {
        let suites = ScratchSuites(prefix: "IconLibraryTests")
        let defaults = try #require(suites.make())
        let item = ItemsFixture.item("Item", bundle: "com.example.icons")
        MenuBarItemIconChoices(defaults: defaults).setImage(image, for: item)
        let data = try #require(defaults.data(forKey: "MenuBarItemManager.iconChoices"))
        return try #require(JSONDecoder().decode([String: StoredItemIcon].self, from: data).values.first)
    }

    @Test("Item icon: the same PNG, drawn as a template")
    func itemIcon() async throws {
        let (library, icon, file) = try await library()
        let choice = try await library.choice(for: icon)
        let picked = try storedItemIcon(#require(ItemIconPickerView.pickedImage(file)))
        let chosen = try storedItemIcon(#require(ItemIconPickerView.pickedImage(choice.data, isTemplate: choice.isTemplate)))
        #expect(chosen.png == picked.png)
        #expect(chosen.isTemplate && !picked.isTemplate)
    }

    @Test("Thaw icon: the same custom image, with dynamic appearance on")
    func thawIcon() async throws {
        let (library, icon, file) = try await library()
        let choice = try await library.choice(for: icon)
        let settings = GeneralSettings()
        settings.customThawIconIsTemplate = false
        ThawIconPicker.choose(file, settings: settings)
        let picked = settings.thawIcon
        #expect(!settings.customThawIconIsTemplate, "a picked file leaves the switch alone")

        ThawIconPicker.choose(choice.data, isTemplate: choice.isTemplate, settings: settings)
        #expect(settings.thawIcon == picked)
        #expect(settings.customThawIconIsTemplate)
    }

    @Test("Section divider: the same image, matching the menu bar's appearance")
    func divider() async throws {
        let (library, icon, file) = try await library()
        let choice = try await library.choice(for: icon)
        let settings = LayoutSettings()
        settings.customSectionDividerIsTemplate = false
        try CustomSectionDividerControls.choose(file, settings: settings)
        let picked = settings.customSectionDividerImage
        #expect(!settings.customSectionDividerIsTemplate)

        settings.customSectionDividerImage = nil
        try CustomSectionDividerControls.choose(choice.data, isTemplate: choice.isTemplate, settings: settings)
        #expect(settings.customSectionDividerImage == picked)
        #expect(settings.customSectionDividerIsTemplate)
    }

    @Test("Folder and custom item icons: the same stored entry, drawn in one color")
    func folderIcon() async throws {
        let (library, icon, file) = try await library()
        let choice = try await library.choice(for: icon)
        var picked = GroupFolders.Style()
        try picked.choosePicked(file)
        var chosen = GroupFolders.Style()
        try chosen.choosePicked(choice.data, isTemplate: choice.isTemplate)
        #expect(chosen.storedEntry["image"] == picked.storedEntry["image"])
        #expect(chosen.customIsTemplate && !picked.customIsTemplate)
    }

    @Test("The sheet shows each pack under its name, filters by name, and hands a pressed icon's data on")
    func grid() async throws {
        let (library, icon, _) = try await library()
        var chosen: [IconLibrary.Choice] = []
        let render = OffscreenRender(
            IconLibrarySheet(library: library) { chosen.append($0) },
            size: CGSize(width: 460, height: 420)
        )
        let texts = await render.texts(once: "Pack")
        #expect(texts.contains("Pack"))
        try render.press(icon.name)
        await render.settle { !chosen.isEmpty }
        let expected = try await library.choice(for: icon)
        #expect(chosen == [expected])

        #expect(IconLibraryGrid.filtered(library.packs, by: "pa").first?.icons.count == 1, "a pack's name keeps all its icons")
        #expect(IconLibraryGrid.filtered(library.packs, by: "STA").first?.icons.map(\.name) == ["star"])
        #expect(IconLibraryGrid.filtered(library.packs, by: "moon").isEmpty)
    }

    @Test("A second press replaces the first, so only the icon pressed last is handed on")
    func lastPressWins() async throws {
        let library = fixtures.makeLibrary()
        let folder = try fixtures.folder("Pack", files: [
            "star.png": IconLibraryFixtures.png(pixels: 64, color: .black),
            "dot.png": IconLibraryFixtures.png(pixels: 64, color: .systemRed),
        ])
        _ = try await library.importFolder(folder)
        let icons = try #require(library.packs.first?.icons)
        var chosen: [IconLibrary.Choice] = []
        let render = OffscreenRender(
            IconLibrarySheet(library: library) { chosen.append($0) },
            size: CGSize(width: 460, height: 420)
        )
        _ = await render.texts(once: "Pack")
        try render.press("star")
        try render.press("dot")
        await render.settle { !chosen.isEmpty }
        var expected: [IconLibrary.Choice] = []
        for icon in icons {
            try await expected.append(library.choice(for: icon))
        }
        #expect(chosen == [expected[0]], "the read of the first press has ended by now too")
    }

    @Test("The item picker offers the library under the app's icons, or alone when the app has none")
    func itemPicker() async throws {
        let (library, _, _) = try await library()
        let render = OffscreenRender(
            ItemIconPickerView(item: ItemsFixture.item("Item"), candidates: [], onDone: {}, library: library),
            size: CGSize(width: 460, height: 420)
        )
        let texts = await render.texts(once: "Pack")
        #expect(texts.contains("No icons found in this app"))
        #expect(!render.elements(role: .button, label: "star").isEmpty)
    }

    @Test("An import says what it added, skipped and left out")
    func importMessage() {
        let full = IconLibraryChanges.message(for: .init(packName: "Glyphs", added: 2, skipped: 1, tooLarge: 2, overLimit: 3))
        #expect(full.contains("Added 2 icons to Glyphs."))
        #expect(full.contains("1 file couldn’t be read"))
        #expect(full.contains("Skipped 2 files larger than 10 MB."))
        #expect(full.contains("3 icons didn’t fit"))
        #expect(IconLibraryChanges.message(for: .init(packName: "Glyphs")) == "No images were found.")
    }

    @Test("The section's changes import images, move a removed pack to the Trash, and report what fails")
    func sectionChanges() async throws {
        let changes = IconLibraryChanges(library: fixtures.makeLibrary())
        let folder = try fixtures.mixedFolder()
        let files = ["star.png", "broken.png"].map { folder.appending(path: $0) }
        await changes.importFiles(files, intoPackNamed: "Mine")
        #expect(changes.status == "Added 1 icon to Mine. 1 file couldn’t be read as an image.")
        #expect(changes.library.packs.map(\.name) == ["Mine"])

        await changes.importFolder(folder)
        #expect(changes.library.packs.map(\.name) == ["Glyphs", "Mine"])
        try await changes.remove(#require(changes.library.packs.first))
        #expect(changes.library.packs.map(\.name) == ["Mine"])
        #expect(changes.status == nil && changes.error == nil && !changes.isWorking)

        struct NoTrash: Error {}
        let noTrash = IconLibraryChanges(library: IconLibrary(directory: fixtures.library) { _ in throw NoTrash() })
        await noTrash.library.reload()
        try await noTrash.remove(#require(noTrash.library.packs.first))
        #expect(noTrash.error != nil, "a volume without a Trash is reported, not deleted from")
        #expect(noTrash.library.packs.map(\.name) == ["Mine"])

        let blocked = fixtures.root.appending(path: "NotAFolder")
        try Data().write(to: blocked)
        let failing = IconLibraryChanges(library: IconLibrary(directory: blocked))
        await failing.importFolder(folder)
        #expect(failing.error != nil)
        failing.error = nil
        failing.showFolder { _ in Issue.record("a file in the way can't be opened as the folder") }
        #expect(failing.error != nil)
    }
}
