//
//  IconLibraryFolderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

@Suite("Icon library on disk")
struct IconLibraryFolderTests {
    private let fixtures = IconLibraryFixtures()

    private func pack(_ name: String) throws -> IconLibraryFolder.Pack {
        try #require(IconLibraryFolder.packs(in: fixtures.library).first { $0.name == name })
    }

    @Test("A folder becomes a pack named after it, its images stored as small PNGs and the unreadable ones counted")
    func importFolder() throws {
        let summary = try IconLibraryFolder.importFolder(fixtures.mixedFolder(), into: fixtures.library)
        #expect(summary == .init(packName: "Glyphs", added: 3, skipped: 1, overLimit: 0), "the text file is not an image")

        let icons = try pack("Glyphs").icons
        #expect(icons.map(\.name) == ["box", "dot", "star"])
        for icon in icons {
            let data = try Data(contentsOf: icon.url)
            let size = try #require(StoredImageData.pngPixelSize(of: data), "\(icon.name) is a PNG")
            #expect(max(size.width, size.height) <= StoredImageData.maximumPixelLength)
        }
        #expect(icons.map(\.isTemplate) == [true, false, true], "one-ink images are templates, a coloured one is not")
        #expect(icons.allSatisfy { $0.url.lastPathComponent.hasSuffix($0.isTemplate ? "Template.png" : ".png") })
    }

    @Test("A second folder with a pack's name gets a numbered name")
    func folderNameClash() throws {
        let folder = try fixtures.mixedFolder()
        _ = try IconLibraryFolder.importFolder(folder, into: fixtures.library)
        let second = try IconLibraryFolder.importFolder(folder, into: fixtures.library)
        #expect(second.packName == "Glyphs 2")
        #expect(IconLibraryFolder.packs(in: fixtures.library).map(\.name) == ["Glyphs", "Glyphs 2"])
    }

    @Test("Files go into the named pack, or the existing one by that name, and clashing names get numbers")
    func importFiles() throws {
        let first = try fixtures.folder("A", files: ["star.png": IconLibraryFixtures.png(pixels: 16, color: .black)])
        let second = try fixtures.folder("B", files: ["starTemplate.png": IconLibraryFixtures.png(pixels: 16, color: .systemBlue)])

        let summary = try IconLibraryFolder.importFiles(
            [first.appending(path: "star.png"), first.appending(path: "missing.png")],
            intoPackNamed: "  Mine/Ours ",
            in: fixtures.library
        )
        #expect(summary == .init(packName: "Mine-Ours", added: 1, skipped: 1, overLimit: 0))
        _ = try IconLibraryFolder.importFiles([second.appending(path: "starTemplate.png")], intoPackNamed: "mine-ours", in: fixtures.library)

        let icons = try pack("Mine-Ours").icons
        #expect(icons.map(\.name) == ["star", "star 2"])
        #expect(icons.map(\.isTemplate) == [true, false], "the flag comes from the pixels, not the file name")
    }

    @Test("A name keeps no Template ending, so a color image is not stored over a one-ink one or read as a template")
    func templateEndingsInNames() throws {
        let folder = try fixtures.folder("Stars", files: [
            "star.png": IconLibraryFixtures.png(pixels: 16, color: .black),
            "starTemplateTemplate.png": IconLibraryFixtures.png(pixels: 16, color: .systemBlue),
        ])
        let summary = try IconLibraryFolder.importFolder(folder, into: fixtures.library)
        #expect(summary.added == 2)
        let icons = try pack("Stars").icons
        #expect(icons.map(\.name) == ["star", "star 2"])
        #expect(icons.map(\.isTemplate) == [true, false])
    }

    @Test("An empty name means the default pack, and a pack that gets nothing is not left behind")
    func packNames() throws {
        #expect(IconLibraryFolder.packName(" .. ") == IconLibraryFolder.defaultPackName)
        #expect(IconLibraryFolder.packName("a:b") == "a-b")

        let broken = try fixtures.folder("Broken", files: ["x.png": Data("x".utf8)])
        let summary = try IconLibraryFolder.importFolder(broken, into: fixtures.library)
        #expect(summary == .init(packName: "Broken", added: 0, skipped: 1, overLimit: 0))
        #expect(IconLibraryFolder.packs(in: fixtures.library).isEmpty)
    }

    @Test("Imports stop at the pack and library caps, and skip files that are too large")
    func caps() throws {
        let png = try IconLibraryFixtures.png(pixels: 16, color: .black)
        let folder = try fixtures.folder("Many", files: ["a.png": png, "b.png": png, "c.png": png])

        let perPack = IconLibraryFolder.Limits(iconsPerPack: 2)
        let summary = try IconLibraryFolder.importFolder(folder, into: fixtures.library, limits: perPack)
        #expect(summary == .init(packName: "Many", added: 2, skipped: 0, overLimit: 1))

        let full = IconLibraryFolder.Limits(libraryByteCount: 2 * png.count)
        let second = try IconLibraryFolder.importFolder(folder, into: fixtures.library, limits: full)
        #expect(second == .init(packName: "Many 2", added: 0, skipped: 0, overLimit: 3), "the first pack already fills it")

        let tiny = IconLibraryFolder.Limits(sourceByteCount: 8)
        let third = try IconLibraryFolder.importFolder(folder, into: fixtures.library, limits: tiny)
        #expect(third == .init(packName: "Many 2", tooLarge: 3))
    }

    @Test("Removing a pack moves its folder away, and a failed move leaves it in place")
    func removePack() throws {
        struct NoTrash: Error {}
        _ = try IconLibraryFolder.importFolder(fixtures.mixedFolder(), into: fixtures.library)
        #expect(throws: NoTrash.self) {
            try IconLibraryFolder.removePack(pack("Glyphs")) { _ in throw NoTrash() }
        }
        #expect(IconLibraryFolder.packs(in: fixtures.library).map(\.name) == ["Glyphs"])

        try IconLibraryFolder.removePack(pack("Glyphs"), trash: fixtures.moveToTrash)
        #expect(IconLibraryFolder.packs(in: fixtures.library).isEmpty)
        #expect(IconLibraryFolder.icons(in: fixtures.trash.appending(path: "Glyphs")).count == 3)
    }

    @Test("An image added in Finder is listed, and choosing it gives a small PNG with its template name")
    func finderAddedImage() throws {
        let packFolder = fixtures.library.appending(path: "Dropped", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: packFolder, withIntermediateDirectories: true)
        try IconLibraryFixtures.svg.write(to: packFolder.appending(path: "logoTemplate.svg"))
        try IconLibraryFixtures.png(pixels: 512, color: .systemRed).write(to: packFolder.appending(path: "big.png"))

        let icons = try pack("Dropped").icons
        #expect(icons.map(\.name) == ["big", "logo"])
        let choices = try icons.map(IconLibraryFolder.choice(for:))
        #expect(choices.map(\.isTemplate) == [false, true])
        for choice in choices {
            let size = try #require(StoredImageData.pngPixelSize(of: choice.data))
            #expect(max(size.width, size.height) == StoredImageData.maximumPixelLength)
        }
        #expect(icons.allSatisfy { IconLibraryFolder.thumbnail(at: $0.url, maximumPixelSize: 44) != nil })
    }
}
