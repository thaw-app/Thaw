//
//  LastBarColors.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation

/// The menu bar color last sampled on each display, kept across launches as sRGB components.
nonisolated struct LastBarColors {
    static let key = "ThawBar.lastBarColors"

    private let defaults: UserDefaults
    private var components: [String: [Double]]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        components = defaults.dictionary(forKey: Self.key) as? [String: [Double]] ?? [:]
    }

    func color(for displayID: CGDirectDisplayID) -> CGColor? {
        guard let rgb = components[String(displayID)], rgb.count == 3 else { return nil }
        return CGColor(srgbRed: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1)
    }

    mutating func remember(_ color: CGColor?, for displayID: CGDirectDisplayID) {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let rgb = color?.converted(to: space, intent: .defaultIntent, options: nil)?.components, rgb.count >= 3
        else { return }
        let rounded = rgb.prefix(3).map { (Double($0) * 255).rounded() / 255 }
        guard components[String(displayID)] != rounded else { return }
        components[String(displayID)] = rounded
        defaults.set(components, forKey: Self.key)
    }
}
