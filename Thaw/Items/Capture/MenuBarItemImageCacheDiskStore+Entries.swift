//
//  MenuBarItemImageCacheDiskStore+Entries.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import ImageIO

/// Reading one saved file's entries: which a build may use, and their pictures.
extension MenuBarItemImageCacheDiskStore {
    /// Distinguishes an absent or discarded save file from one that could not be read.
    nonisolated enum ReadResult {
        case loaded(SaveFileContents)
        case absent
        case failed
    }

    /// Convenience wrapper returning only loaded contents.
    nonisolated func readSaveFile() -> SaveFileContents? {
        guard case let .loaded(file) = readSaveFileResult() else { return nil }
        return file
    }

    /// Reads the save file, telling a genuinely missing one from an inaccessible one.
    nonisolated func readExistingSaveFileData() -> Result<(data: Data, url: URL)?, any Error> {
        guard let url = cacheFileURL else { return .success(nil) }
        do {
            return .success((try Data(contentsOf: url), url))
        } catch where Self.isMissingFileError(error) {
            return .success(nil)
        } catch {
            return .failure(error)
        }
    }

    static nonisolated func isMissingFileError(_ error: any Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == NSCocoaErrorDomain
            && (nsError.code == NSFileReadNoSuchFileError || nsError.code == NSFileNoSuchFileError)
            || (nsError.domain == NSPOSIXErrorDomain && nsError.code == Int(ENOENT))
    }

    /// Decodes one file entry into a capture, or nil when its pixels cannot
    /// be read.
    nonisolated func decodeEntry(_ entry: [String: Any]) -> MenuBarItemGlyphCapture? {
        guard let scale = entry["scale"] as? Double,
              let data = entry["png"] as? Data,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return MenuBarItemGlyphCapture(
            cgImage: cgImage,
            scale: CGFloat(scale),
            isFromEarlierBuild: entry[Self.earlierBuildKey] as? Bool ?? false
        )
    }

    /// The entry key marking a picture an earlier build took.
    static nonisolated let earlierBuildKey = "earlierBuild"

    /// The entries a read may use from a file, or nil when the file has nothing this build can use
    /// and should be deleted. See ImageCacheFileValidity.Verdict.
    static nonisolated func readableEntries(
        _ entries: [String: [String: Any]],
        fileVersion: Int?,
        fileBuild: String?,
        cacheVersion: Int,
        appBuild: String? = ImageCacheFileValidity.appBuild
    ) -> [String: [String: Any]]? {
        switch ImageCacheFileValidity.verdict(fileVersion: fileVersion, fileBuild: fileBuild, cacheVersion: cacheVersion, appBuild: appBuild) {
        case .current:
            return entries
        case .otherBuild:
            let kept = entriesKeptAcrossBuilds(entries)
            return kept.isEmpty ? nil : kept
        case .otherFormat:
            return nil
        }
    }

    /// The entries of another build's file that a read keeps: hidden items' pictures, each marked as
    /// an earlier build's. A visible item's picture is taken again within seconds, so it is dropped.
    static nonisolated func entriesKeptAcrossBuilds(_ entries: [String: [String: Any]]) -> [String: [String: Any]] {
        entries.reduce(into: [:]) { kept, element in
            guard element.value["concealed"] as? Bool == true else { return }
            var entry = element.value
            entry[earlierBuildKey] = true
            kept[element.key] = entry
        }
    }
}
