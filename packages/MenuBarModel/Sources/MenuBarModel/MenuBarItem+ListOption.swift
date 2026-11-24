//
//  MenuBarItem+ListOption.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

public extension MenuBarItem {
    struct ListOption: OptionSet, Sendable {
        public let rawValue: Int

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }

        public static let onScreen = ListOption(rawValue: 1 << 0)

        public static let activeSpace = ListOption(rawValue: 1 << 1)
    }
}
