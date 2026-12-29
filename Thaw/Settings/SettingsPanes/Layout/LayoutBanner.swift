//
//  LayoutBanner.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import MenuBarModel

/// The one warning the Layout pane shows above its bars.
///
/// Several can be true at once, and stacked they push the bars off the first screen. The pane shows the
/// most serious and leaves the rest until it is dealt with.
nonisolated enum LayoutBanner: Equatable {
    /// macOS has Thaw switched off in its menu bar settings, so nothing in the pane can work.
    case deniedBySystem
    /// Thaw runs from outside /Applications, where macOS leaves its own icon off the bar.
    case outsideApplications
    /// Some running apps' items cannot be read.
    case outOfReach
    /// macOS is hiding items behind its own overflow arrow because the bar has no room for them.
    case outOfRoom
    /// macOS leaves Visible items off a bar that has room, as it does to some apps while the Standard
    /// hiding method has anything hidden.
    case hiddenByMacOS
    /// Icons are drawn from app icons because Screen Recording is off.
    case noScreenRecording
    /// macOS left a capture unanswered, so Thaw is waiting before it asks again.
    case capturePaused

    static func mostSerious(
        isDeniedBySystem: Bool,
        runsOutsideApplications: Bool = false,
        hasItemsOutOfReach: Bool,
        isOutOfRoom: Bool,
        hasItemsMacOSHides: Bool,
        hasScreenRecording: Bool,
        isCapturePaused: Bool = false
    ) -> LayoutBanner? {
        if isDeniedBySystem { return .deniedBySystem }
        if runsOutsideApplications { return .outsideApplications }
        if hasItemsOutOfReach { return .outOfReach }
        if isOutOfRoom { return .outOfRoom }
        if hasItemsMacOSHides { return .hiddenByMacOS }
        if !hasScreenRecording { return .noScreenRecording }
        return isCapturePaused ? .capturePaused : nil
    }

    /// Whether tips may sit beside this warning. A tip under a warning that something is broken is noise.
    static func allowsTips(beside banner: LayoutBanner?) -> Bool {
        banner == nil || banner == .noScreenRecording
    }

    /// The Visible items macOS is not drawing, in bar order.
    static func itemsNotDrawn(visibleItems: [MenuBarItem], notDrawnTags: Set<MenuBarItemTag>) -> [MenuBarItem] {
        visibleItems.filter { notDrawnTags.contains($0.tag) }
    }

    /// The names of the Visible items macOS is not drawing, in bar order, each name once.
    static func namesNotDrawn(visibleItems: [MenuBarItem], notDrawnTags: Set<MenuBarItemTag>) -> [String] {
        Array(itemsNotDrawn(visibleItems: visibleItems, notDrawnTags: notDrawnTags).map(\.displayName).uniqued())
    }
}
