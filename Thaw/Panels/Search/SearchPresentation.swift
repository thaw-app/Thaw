//
//  SearchPresentation.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

// MARK: - SearchPresentation

/// Floe's two launcher layouts; they differ only in whether the list shows
/// before you type. Raw values are stored, so never rename them.
nonisolated enum SearchPresentation: String, CaseIterable, Identifiable {
    /// The list is always shown under the search field.
    case extended
    /// Only the search field until something is typed.
    case compact

    var id: String {
        rawValue
    }

    /// Also reads the old panel styles: Compact listed nothing until you typed,
    /// Detailed and Large listed everything.
    init?(storedValue: String) {
        switch storedValue {
        case "launcher": self = .compact
        case "inspector", "assisted": self = .extended
        default: self.init(rawValue: storedValue)
        }
    }

    var localized: LocalizedStringKey {
        switch self {
        case .extended: "Extended"
        case .compact: "Compact"
        }
    }

    /// The picker's note.
    var summary: LocalizedStringKey {
        switch self {
        case .extended: "Always lists your items under the search field."
        case .compact: "Only the search field until you type."
        }
    }

    /// Whether the panel is only its search field for this query.
    func isCollapsed(query: String) -> Bool {
        self == .compact && query.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

// MARK: - Panel geometry

/// The search panel's measures: Floe's launcher.
nonisolated enum SearchPanelGeometry {
    /// The panel open, field and list, at the default text size.
    static let fullSize = CGSize(width: 750, height: 474)

    /// Room for the glass to draw its own shadow: AppKit's would outline the
    /// window's square corners.
    static let margin: CGFloat = 40

    /// The panel open at a text size. Larger text grows the panel, so the list
    /// keeps its row count and the footer its hints. Smaller text keeps the
    /// default size, since key caps and margins don't shrink.
    static func fullSize(_ textSize: ThawTextSize) -> CGSize {
        CGSize(width: max(fullSize.width, textSize.scaled(fullSize.width)), height: max(fullSize.height, textSize.scaled(fullSize.height)))
    }

    /// The two pieces: the field's, the gap and the list's.
    static func pieceHeights(isCollapsed: Bool, textSize: ThawTextSize = .default) -> PanelPieceHeights {
        .launcher(height: fullSize(textSize).height, isCollapsed: isCollapsed)
    }

    /// The glass the panel draws, collapsed to the field alone or open.
    static func contentSize(isCollapsed: Bool, textSize: ThawTextSize = .default) -> CGSize {
        CGSize(width: fullSize(textSize).width, height: pieceHeights(isCollapsed: isCollapsed, textSize: textSize).total)
    }

    /// The window: the content and the margin on every side.
    static func windowSize(isCollapsed: Bool, textSize: ThawTextSize = .default) -> CGSize {
        let content = contentSize(isCollapsed: isCollapsed, textSize: textSize)
        return CGSize(width: content.width + margin * 2, height: content.height + margin * 2)
    }

    /// The glass inside a window frame.
    static func glass(in windowFrame: CGRect) -> CGRect {
        windowFrame.insetBy(dx: margin, dy: margin)
    }

    /// The Thaw icon the panel eases in from. Nil when the icon isn't on this screen; the panel then scales about its
    /// centre.
    static func growthOrigin(icon: CGRect?, on screenFrame: CGRect) -> CGRect? {
        guard let icon, !icon.isEmpty, screenFrame.contains(icon) else { return nil }
        return icon
    }

    /// Where the window goes, placed as if it were open, so the field is in
    /// the same spot on screen whether or not the panel is collapsed.
    static func frame(isCollapsed: Bool, textSize: ThawTextSize = .default, in visibleFrame: CGRect) -> CGRect {
        let size = windowSize(isCollapsed: isCollapsed, textSize: textSize)
        let top = visibleFrame.minY + visibleFrame.height * 0.62 + windowSize(isCollapsed: false, textSize: textSize).height / 2
        let clampedTop = min(top, visibleFrame.maxY + margin)
        return CGRect(
            x: (visibleFrame.midX - size.width / 2).rounded(),
            y: (clampedTop - size.height).rounded(),
            width: size.width,
            height: size.height
        )
    }
}
