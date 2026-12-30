//
//  MenuBarItemTag+MultilineStatus.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

public extension MenuBarItemTag {
    /// Keeps the stable first line, falling back to the raw title if it starts with a newline to avoid empty identities.
    static func canonicalFirstLineTitle(_ raw: String) -> String {
        guard let firstLine = raw.split(
            separator: "\n",
            maxSplits: 1,
            omittingEmptySubsequences: false
        ).first else {
            return raw
        }
        let trimmed = firstLine.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? raw : trimmed
    }
}
