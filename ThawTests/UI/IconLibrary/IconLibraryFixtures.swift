//
//  IconLibraryFixtures.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// Image files in a temporary folder, deleted with the fixture.
final class IconLibraryFixtures {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "IconLibraryTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    var library: URL {
        root.appending(path: "Library", directoryHint: .isDirectory)
    }

    /// Where removed packs go instead of the user's Trash.
    var trash: URL {
        root.appending(path: "Trash", directoryHint: .isDirectory)
    }

    /// A library in this fixture's folder, whose removals move into trash.
    @MainActor
    func makeLibrary() -> IconLibrary {
        IconLibrary(directory: library, trash: moveToTrash)
    }

    var moveToTrash: @Sendable (URL) throws -> Void {
        { [trash] url in
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: url, to: trash.appending(path: url.lastPathComponent))
        }
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    /// A square PNG with a filled middle: black reads as one ink, a colour does not.
    static func png(pixels: Int, color: NSColor) throws -> Data {
        let rep = try #require(NSBitmapImageRep.rgba(width: pixels, height: pixels))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color.setFill()
        NSRect(x: pixels / 4, y: pixels / 4, width: pixels / 2, height: pixels / 2).fill()
        NSGraphicsContext.restoreGraphicsState()
        return try #require(rep.representation(using: .png, properties: [:]))
    }

    static let svg = Data("""
    <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"><rect x="4" y="4" width="16" height="16" fill="black"/></svg>
    """.utf8)

    /// A folder at root/name holding files.
    func folder(_ name: String, files: [String: Data]) throws -> URL {
        let folder = root.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (file, data) in files {
            try data.write(to: folder.appending(path: file))
        }
        return folder
    }

    /// The standard set: a large black glyph, a small coloured one, an SVG, a broken PNG and a text file.
    func mixedFolder(_ name: String = "Glyphs") throws -> URL {
        try folder(name, files: [
            "star.png": Self.png(pixels: 256, color: .black),
            "dot.png": Self.png(pixels: 32, color: .systemRed),
            "box.svg": Self.svg,
            "broken.png": Data("not a png".utf8),
            "README.txt": Data("notes".utf8),
        ])
    }
}
