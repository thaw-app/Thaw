//
//  LayoutBarEditability.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

// Disabling the bars in SwiftUI stops none of the AppKit input under them, so each input asks the scroll view.

extension LayoutBarContainer {
    var isEditable: Bool {
        (enclosingScrollView as? LayoutBarScrollView)?.isEditable ?? true
    }
}

extension LayoutBarItemView {
    var isLayoutEditable: Bool {
        (superview as? LayoutBarContainer)?.isEditable ?? true
    }

    /// VoiceOver reads a locked bar's tiles as dimmed.
    override func isAccessibilityEnabled() -> Bool {
        isLayoutEditable && super.isAccessibilityEnabled()
    }
}

/// Dims less under Increase Contrast, since locked bars still show the layout.
struct LayoutLockedDim: ViewModifier {
    let isLocked: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.opacity(Self.opacity(isLocked: isLocked, increasedContrast: contrast == .increased))
    }

    nonisolated static func opacity(isLocked: Bool, increasedContrast: Bool) -> Double {
        guard isLocked else { return 1 }
        return increasedContrast ? 0.8 : 0.5
    }
}

extension View {
    /// Dims locked bars and takes no clicks on them. Apply it under anything drawn over the bars that should still work.
    func layoutBarsLocked(_ isLocked: Bool) -> some View {
        allowsHitTesting(!isLocked)
            .modifier(LayoutLockedDim(isLocked: isLocked))
    }
}

extension LayoutSelectionInteraction {
    /// Presses on a locked bar go nowhere. Keys and presses elsewhere in the window pass.
    static func passingLocked(_ event: NSEvent, hitsBar: Bool) -> NSEvent? {
        switch event.type {
        case .leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown:
            hitsBar ? nil : event
        default:
            event
        }
    }
}
