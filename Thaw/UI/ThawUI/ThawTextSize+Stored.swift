//
//  ThawTextSize+Stored.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawUI

extension ThawTextSize {
    /// The size windows draw at, for AppKit code that sizes a panel before SwiftUI lays it out.
    static func stored(in defaults: UserDefaults = .standard) -> ThawTextSize {
        defaults.string(forKey: defaultsKey).flatMap(ThawTextSize.init(rawValue:)) ?? .default
    }
}
