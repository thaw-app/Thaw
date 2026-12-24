//
//  FoldedAbsentees.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

nonisolated enum FoldedAbsentees {
    static func isMovable(namespace: String) -> Bool {
        !namespace.isEmpty && !namespace.hasPrefix("com.apple.") && !namespace.hasPrefix("com.stonerl.Thaw")
    }

    static func namespace(of identifier: String) -> String {
        identifier.split(separator: ":", maxSplits: 1).first.map(String.init) ?? ""
    }
}
