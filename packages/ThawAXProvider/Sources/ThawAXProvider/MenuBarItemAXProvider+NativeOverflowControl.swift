//
//  MenuBarItemAXProvider+NativeOverflowControl.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawAXCore

public extension MenuBarAgentWindow.Entry {
    var isTransientIndicator: Bool {
        guard let agentIdentifier else { return false }
        return MenuBarItemTag(namespace: .menuBarAgent, title: agentIdentifier).isTransientIndicator
    }

    /// The agent keeps both sets of slots in AX. Before the arrows it shows
    /// activity pills when folded and the overflow items when expanded.
    func isVisible(alongside control: Self) -> Bool {
        frame.minX >= control.frame.minX || isTransientIndicator != control.isExpandedOverflowIndicator
    }
}

nonisolated extension MenuBarItemAXProvider {
    private static let overflowDiagLog = DiagLog(category: "MenuBarItemAXProvider")

    /// The native overflow chevron, by AXOverflowButton, by its AXButton role
    /// (not its localized title), or by the memo's last-seen frames.
    ///
    /// A control found by its element or role is on the bar now, so the memo learns of it. Items folded behind
    /// the control are put in order by the memo, which must not be older than the frames read with it.
    static func isNativeOverflowControl(
        _ child: AXElement,
        frame: CGRect,
        role: String?,
        readAt: ContinuousClock.Instant,
        namespace: MenuBarItemTag.Namespace,
        signature: (elements: [AXElement], frames: [CGRect])
    ) -> Bool {
        let isSeenNow = signature.elements.contains(child)
            || namespace == .menuBarAgent && AXPrimitives.isMenuBarAgentOverflowRole(role)
        if isSeenNow {
            recordWalkedNativeOverflow(at: frame, readAt: readAt)
        }
        let matches = isSeenNow || signature.frames.contains(where: { Self.frame(frame, matches: $0) })
        if matches {
            overflowDiagLog.debug("menuBarItems: skipping native overflow control (\(isSeenNow ? "structural" : "frame")) frame=\(frame)")
        }
        return matches
    }
}

public nonisolated extension MenuBarItemAXProvider {
    /// The engine's own view can trail the arrow's removal.
    static func nativeOverflowRecentlyAbsent(
        on display: CGDirectDisplayID, within window: Duration, now: ContinuousClock.Instant = .now
    ) -> Bool {
        overflowObservationMemo.withLock { memo in
            guard let entry = memo[display], entry.observation == .absent, let fullReadAt = entry.fullReadAt else {
                return false
            }
            return now - fullReadAt < window
        }
    }
}
