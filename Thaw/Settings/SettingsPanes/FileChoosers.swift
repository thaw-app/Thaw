//
//  FileChoosers.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import UniformTypeIdentifiers

/// The panels a settings page opens to choose a file. Tests supply their own, so none opens.
@MainActor
struct FileChoosers {
    var save: @MainActor (_ suggestedName: String) -> URL?
    var open: @MainActor () -> URL?

    /// Panels that take files of one type.
    static func panels(for type: UTType) -> FileChoosers {
        FileChoosers(save: { chooseDestination(suggestedName: $0, type: type) }, open: { chooseFile(type: type) })
    }

    static func chooseDestination(suggestedName: String, type: UTType) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    private static func chooseFile(type: UTType) -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [type]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        return panel.runModal() == .OK ? panel.url : nil
    }
}
