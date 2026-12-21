//
//  IconLibraryFolder.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ImageIO
import UniformTypeIdentifiers

/// The icon library on disk: one folder per pack, each holding images. Imported images are
/// stored as small PNGs, and a name ending in Template marks one drawn in the menu bar's own
/// color, as macOS names template images. Images added in Finder are listed too.
nonisolated enum IconLibraryFolder {
    /// How much an import may add. Normalised icons are a few kilobytes each, so the library
    /// holds a few thousand of them.
    struct Limits {
        static let standard = Limits()

        var iconsPerPack = 500
        var libraryByteCount = 20 * 1024 * 1024
        /// A larger file is skipped rather than decoded.
        var sourceByteCount = 10 * 1024 * 1024
    }

    static let templateSuffix = "Template"

    static var defaultPackName: String {
        String(localized: "My icons", comment: "The icon pack images go into when they are added without a pack name.")
    }

    struct Icon: Identifiable, Hashable {
        let url: URL
        let name: String
        let isTemplate: Bool

        var id: URL {
            url
        }
    }

    struct Pack: Identifiable, Hashable {
        let url: URL
        let icons: [Icon]

        var name: String {
            url.lastPathComponent
        }

        var id: URL {
            url
        }
    }

    /// An icon's data as a picked file gives it, and whether to draw it in one color.
    struct Choice: Equatable {
        let data: Data
        let isTemplate: Bool
    }

    struct ImportSummary: Equatable {
        var packName: String
        var added = 0
        /// Files that couldn't be read as images.
        var skipped = 0
        /// Files larger than an import reads.
        var tooLarge = 0
        /// Images left out because the pack or the library was full.
        var overLimit = 0
    }

    // MARK: Reading

    static func packs(in directory: URL) -> [Pack] {
        subfolders(of: directory)
            .map { Pack(url: $0, icons: icons(in: $0)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func icons(in pack: URL) -> [Icon] {
        imageFiles(in: pack)
            .map { url in
                let base = url.deletingPathExtension().lastPathComponent
                let isTemplate = base.hasSuffix(templateSuffix) && base.count > templateSuffix.count
                return Icon(url: url, name: isTemplate ? String(base.dropLast(templateSuffix.count)) : base, isTemplate: isTemplate)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func choice(for icon: Icon) throws -> Choice {
        try Choice(data: StoredImageData.normalizedPNG(Data(contentsOf: icon.url)), isTemplate: icon.isTemplate)
    }

    /// A small picture of the icon for a grid tile, without decoding the image at full size.
    static func thumbnail(at url: URL, maximumPixelSize: Int) -> CGImage? {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
        ] as CFDictionary
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
        {
            return thumbnail
        }
        guard fileSize(url) <= Limits.standard.sourceByteCount, let image = NSImage(contentsOf: url) else { return nil }
        var rect = CGRect(x: 0, y: 0, width: maximumPixelSize, height: maximumPixelSize)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }

    // MARK: Changing

    /// Adds the images directly inside folder as a new pack named after it.
    static func importFolder(_ folder: URL, into directory: URL, limits: Limits = .standard) throws -> ImportSummary {
        try withAccess(to: folder) {
            let taken = Set(subfolders(of: directory).map(\.lastPathComponent))
            let name = uniqueName(packName(folder.lastPathComponent), taken: taken)
            return try add(imageFiles(in: folder), toPackNamed: name, in: directory, limits: limits)
        }
    }

    /// Adds image files to the pack with this name, making it when it doesn't exist.
    static func importFiles(_ files: [URL], intoPackNamed name: String, in directory: URL, limits: Limits = .standard) throws -> ImportSummary {
        let name = packName(name)
        let existing = subfolders(of: directory).first { $0.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame }
        return try add(files, toPackNamed: existing?.lastPathComponent ?? name, in: directory, limits: limits)
    }

    /// Moves the pack's folder away with trash, which leaves it in place when it throws.
    static func removePack(_ pack: Pack, trash: (URL) throws -> Void) throws {
        try trash(pack.url)
    }

    /// Moves a folder to the Trash, so a removal can be undone in Finder. Throws on a volume
    /// without one rather than deleting.
    static func moveToTrash(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    /// The name a pack folder gets: no path separators, no leading dot, and never empty.
    static func packName(_ proposed: String) -> String {
        let cleaned = proposed
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .drop { $0 == "." }
        return cleaned.isEmpty ? defaultPackName : String(cleaned.prefix(80))
    }

    private static func add(_ files: [URL], toPackNamed name: String, in directory: URL, limits: Limits) throws -> ImportSummary {
        let pack = directory.appending(path: name, directoryHint: .isDirectory)
        let isNew = !FileManager.default.fileExists(atPath: pack.path)
        try FileManager.default.createDirectory(at: pack, withIntermediateDirectories: true)
        let existing = icons(in: pack)
        var summary = ImportSummary(packName: name)
        var count = existing.count
        var libraryBytes = byteCount(of: directory)
        var taken = Set(existing.map { $0.name.lowercased() })
        for file in files.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
            guard count < limits.iconsPerPack else {
                summary.overLimit += 1
                continue
            }
            let png: Choice
            switch source(at: file, maximumByteCount: limits.sourceByteCount) {
            case let .image(choice):
                png = choice
            case .tooLarge:
                summary.tooLarge += 1
                continue
            case .unreadable:
                summary.skipped += 1
                continue
            }
            guard libraryBytes + png.data.count <= limits.libraryByteCount else {
                summary.overLimit += 1
                continue
            }
            let base = uniqueName(iconName(file), taken: taken)
            let fileName = base + (png.isTemplate ? templateSuffix : "")
            try png.data.write(to: pack.appending(path: fileName).appendingPathExtension("png"), options: .atomic)
            taken.insert(base.lowercased())
            count += 1
            libraryBytes += png.data.count
            summary.added += 1
        }
        if isNew, summary.added == 0 {
            try? FileManager.default.removeItem(at: pack)
        }
        return summary
    }

    /// What an import makes of one file.
    private enum Source {
        case image(Choice)
        case tooLarge
        case unreadable
    }

    private static func source(at file: URL, maximumByteCount: Int) -> Source {
        let source = try? withAccess(to: file) { () -> Source in
            guard fileSize(file) <= maximumByteCount else { return .tooLarge }
            guard let png = try? StoredImageData.normalizedPNG(Data(contentsOf: file)), let image = NSImage(data: png) else {
                return .unreadable
            }
            return .image(Choice(data: png, isTemplate: image.isSingleInk))
        }
        return source ?? .unreadable
    }

    /// The file's name without any Template ending. One left on would be read back as the template mark,
    /// and "starTemplate" in color would land on the file of a one-ink "star".
    private static func iconName(_ file: URL) -> String {
        let base = file.deletingPathExtension().lastPathComponent.replacingOccurrences(of: ":", with: "-")
        var name = String(base.trimmingCharacters(in: .whitespacesAndNewlines).drop { $0 == "." }.prefix(80))
        while name.hasSuffix(templateSuffix), name.count > templateSuffix.count {
            name = String(name.dropLast(templateSuffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return name.isEmpty ? "Icon" : name
    }

    /// The name itself, or the name with the first free number after it.
    private static func uniqueName(_ name: String, taken: Set<String>) -> String {
        let lowercased = Set(taken.map { $0.lowercased() })
        guard lowercased.contains(name.lowercased()) else { return name }
        var number = 2
        while lowercased.contains("\(name) \(number)".lowercased()) {
            number += 1
        }
        return "\(name) \(number)"
    }

    // MARK: Files

    private static func subfolders(of directory: URL) -> [URL] {
        contents(of: directory).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    private static func imageFiles(in folder: URL) -> [URL] {
        contents(of: folder).filter(isImageFile)
    }

    private static func contents(of directory: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )) ?? []
    }

    /// Whatever NSImage can read: bitmaps, SVG and PDF.
    private static func isImageFile(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image) || type.conforms(to: .pdf)
    }

    private static func fileSize(_ url: URL) -> Int {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    }

    private static func byteCount(of directory: URL) -> Int {
        subfolders(of: directory).reduce(0) { total, pack in
            imageFiles(in: pack).reduce(total) { $0 + fileSize($1) }
        }
    }

    private static func withAccess<T>(to url: URL, _ body: () throws -> T) throws -> T {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try body()
    }
}
