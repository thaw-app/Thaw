//
//  PunktoCustomIcon.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import UniformTypeIdentifiers

/// The picture the user chose for Punkto's item. Punkto keeps its own PNG copy, so the original
/// can move or go without the item changing.
enum PunktoCustomIcon {
    private static let size = NSSize(width: 17, height: 17)

    static var url: URL {
        URL.applicationSupportDirectory
            .appending(path: "Punkto", directoryHint: .isDirectory)
            .appending(path: "StatusIcon.png")
    }

    static var exists: Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// The saved picture, drawn as a template so it takes the menu bar's colors.
    static func load() -> NSImage? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        image.size = size
        image.isTemplate = true
        return image
    }

    /// Asks for a picture and saves it. Returns whether one was saved.
    @discardableResult
    static func choose() -> Bool {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose Menu Bar Icon", bundle: .module)
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        NSApp.activate()
        guard panel.runModal() == .OK, let source = panel.url else { return false }
        return save(from: source)
    }

    static func save(from source: URL) -> Bool {
        guard let image = NSImage(contentsOf: source),
              let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: url, options: .atomic)
            return true
        } catch {
            PunktoModel.log.error("icon not saved: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
