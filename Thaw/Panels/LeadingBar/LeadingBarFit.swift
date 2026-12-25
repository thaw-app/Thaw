//
//  LeadingBarFit.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// What the bar shows in the room an app's menus leave. Profiles fold into one menu before any shortcut
/// is dropped, and the last shortcuts go first.
nonisolated struct LeadingBarFit: Equatable {
    enum Profiles: Equatable {
        case none, menu, names
    }

    static let padding: CGFloat = 6
    static let spacing: CGFloat = 4
    static let shortcutWidth: CGFloat = 24

    var profiles: Profiles
    var shortcutCount: Int
    var width: CGFloat

    /// Nil when nothing fits. nameWidths is empty when profiles are not shown.
    static func best(room: CGFloat, nameWidths: [CGFloat], menuWidth: CGFloat, shortcutCount: Int) -> Self? {
        var profileChoices: [(Profiles, [CGFloat])] = [(nameWidths.isEmpty ? .none : .names, nameWidths)]
        // The menu also carries its arrow, so it can be wider than one or two short names.
        if !nameWidths.isEmpty, menuWidth < total(nameWidths) - padding * 2 {
            profileChoices.append((.menu, [menuWidth]))
        }
        for (profiles, widths) in profileChoices {
            let width = total(widths + Array(repeating: shortcutWidth, count: shortcutCount))
            if width > 0, width <= room {
                return Self(profiles: profiles, shortcutCount: shortcutCount, width: width)
            }
        }
        guard let last = profileChoices.last else { return nil }
        for count in stride(from: shortcutCount - 1, through: 0, by: -1) {
            let width = total(last.1 + Array(repeating: shortcutWidth, count: count))
            if width > 0, width <= room {
                return Self(profiles: last.0, shortcutCount: count, width: width)
            }
        }
        return nil
    }

    private static func total(_ widths: [CGFloat]) -> CGFloat {
        guard !widths.isEmpty else { return 0 }
        return widths.reduce(0, +) + CGFloat(widths.count - 1) * spacing + padding * 2
    }
}
