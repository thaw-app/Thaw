//
//  SeamHidingMethod.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// Seam: Thaw's HidingMethod without its SwiftUI strings and the native-hiding switches.
nonisolated enum HidingMethod: Int {
    case native = 0
    case standard = 1

    init(nativeAppHidingEnabled: Bool) {
        self = nativeAppHidingEnabled ? .native : .standard
    }

    var usesNativeAppHiding: Bool {
        self == .native
    }
}
