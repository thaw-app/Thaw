//
//  GroupFolderStyleTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// What a folder icon draws for each kind of icon and colour, and how its style is stored.
/// The images are drawn into bitmaps; no folder icon is put in the menu bar.
@MainActor
@Suite("Group folder styles")
struct GroupFolderStyleTests {
    private typealias Style = GroupFolders.Style

    private static let red = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
    private static let blue = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)

    private func pickedStyle(isTemplate: Bool, color: NSColor? = nil) throws -> Style {
        var style = Style(color: color, customIsTemplate: isTemplate)
        try style.choose(.data(TestImages.png(width: 50, height: 20)))
        return style
    }

    /// The image's colour at its centre, in sRGB.
    private func centreColor(of image: NSImage) throws -> NSColor {
        let center = CGPoint(x: image.size.width / 2, y: image.size.height / 2)
        return try #require(TestImages.color(of: image, at: center).usingColorSpace(.sRGB))
    }

    @Test("A symbol is a template without a colour, and drawn in the colour with one")
    func symbols() throws {
        let plain = try #require(Style(image: .symbol("star")).menuBarImage())
        let colored = try #require(Style(image: .symbol("star"), color: Self.red).menuBarImage())
        #expect(plain.isTemplate)
        #expect(!colored.isTemplate)
    }

    @Test("Folders offer Thaw's icons except the arrows and chevrons, and each draws as a template")
    func thawIcons() throws {
        #expect(Style.thawIcons.map(\.name) == [.door, .dot, .ellipsis, .iceCube, .sunglasses])
        for icon in Style.thawIcons {
            let image = try #require(Style(image: icon.hidden).menuBarImage(), "\(icon.name)")
            #expect(image.isTemplate, "\(icon.name)")
        }
    }

    @Test("One of Thaw's own drawings takes the colour as a symbol does")
    func thawIconColor() throws {
        let dot = try #require(Style.thawIcons.first { $0.name == .dot })
        let image = try #require(Style(image: dot.hidden, color: Self.blue).menuBarImage())
        #expect(!image.isTemplate)
        let drawn = try centreColor(of: image)
        #expect(drawn.alphaComponent > 0.9)
        #expect(drawn.blueComponent > 0.9 && drawn.redComponent < 0.1)
    }

    @Test("A picked image is fitted to the menu bar, and is a template only when it matches the menu bar")
    func pickedImage() throws {
        let colored = try #require(pickedStyle(isTemplate: false).menuBarImage())
        #expect(!colored.isTemplate)
        #expect(abs(colored.size.width - ControlItemImage.maximumSize.width) < 0.5, "the wide side reaches the limit")
        #expect(abs(colored.size.height - 10) < 0.5, "the shape is kept")
        #expect(try #require(pickedStyle(isTemplate: true).menuBarImage()).isTemplate)
    }

    @Test("The colour tints a picked image drawn in one colour, and leaves one in its own colours alone")
    func pickedImageColor() throws {
        let own = try pickedStyle(isTemplate: false, color: Self.blue)
        #expect(!own.takesColor)
        #expect(try centreColor(of: #require(own.menuBarImage())).redComponent > 0.9)

        let tinted = try pickedStyle(isTemplate: true, color: Self.blue)
        #expect(tinted.takesColor)
        let image = try #require(tinted.menuBarImage())
        #expect(!image.isTemplate)
        #expect(try centreColor(of: image).blueComponent > 0.9)
    }

    @Test("An icon that no longer resolves draws the default folder", arguments: [
        ControlItemImage.symbol("no.such.symbol.anywhere"),
        .catalog("NoSuchCatalogImage"),
        .data(Data("not an image".utf8)),
    ])
    func fallback(image: ControlItemImage) throws {
        let folder = try #require(Style().menuBarImage())
        let drawn = try #require(Style(image: image).menuBarImage())
        #expect(drawn.isTemplate)
        #expect(drawn.size == folder.size)
    }

    @Test("A picked image stays on offer after another icon is chosen")
    func remembersPickedImage() throws {
        var style = try pickedStyle(isTemplate: false)
        let picked = try #require(style.lastCustomImage)
        #expect(style.showsPickedImage)

        style.choose(.symbol("star"))
        #expect(!style.showsPickedImage)
        #expect(style.takesColor)
        #expect(style.lastCustomImage == picked)
    }

    @Test("Each kind of icon is stored as strings and read back as it was")
    func storedEntries() throws {
        let catalog = Style(image: .catalog("DotFill"), color: Self.red)
        #expect(catalog.storedEntry == ["catalog": "DotFill", "color": "#FF0000"])
        #expect(Style(storedEntry: catalog.storedEntry) == catalog)

        let picked = try pickedStyle(isTemplate: true)
        let data = try #require(picked.lastCustomImage)
        #expect(picked.storedEntry == ["image": data.base64EncodedString(), "template": "true"])
        #expect(Style(storedEntry: picked.storedEntry) == picked)
    }

    @Test("A picked image is forgotten once another icon is stored, as the Thaw icon forgets it")
    func storedEntryDropsHiddenImage() throws {
        var style = try pickedStyle(isTemplate: false)
        style.choose(.symbol("star"))
        #expect(style.storedEntry == ["symbol": "star"])
    }

    @Test("Stored image data that isn't base64 falls back to the symbol beside it")
    func unreadableStoredImage() {
        let style = Style(storedEntry: ["image": "%%%", "symbol": "star"])
        #expect(style.image == .symbol("star"))
        #expect(style.lastCustomImage == nil)
    }
}
