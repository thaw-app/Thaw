//
//  MenuBarAgentWindow+AX.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import ApplicationServices
import CoreGraphics

public extension AXPrimitives {
    /// One entry per child of MenuBarAgent's window, or nil when the agent or its window cannot be read.
    /// The window is the agent's first bar window, which can be any display's bar, unless display names the bar to read.
    static func menuBarAgentWindowEntries(
        onDisplay display: CGRect? = nil,
        messagingTimeout: Float = defaultMessagingTimeout
    ) -> [MenuBarAgentWindow.Entry]? {
        autoreleasepool {
            guard let (window, agentPID) = menuBarAgentWindow(onDisplay: display, messagingTimeout: messagingTimeout) else { return nil }
            return menuBarAgentEntries(in: window, agentPID: agentPID, messagingTimeout: messagingTimeout)
        }
    }

    /// Entries for every matching per-Space bar window of MenuBarAgent on `display`, preserving per-window
    /// and window-discovery read failures as nil elements, or nil when no matching bar windows exist.
    static func menuBarAgentWindowEntrySets(
        onDisplay display: CGRect,
        messagingTimeout: Float = defaultMessagingTimeout
    ) -> [[MenuBarAgentWindow.Entry]?]? {
        autoreleasepool {
            guard let agentPID = menuBarAgentPID() else { return nil }
            let discovery = menuBarAgentWindows(for: agentPID, onDisplay: display, messagingTimeout: messagingTimeout)
            if discovery.windows.isEmpty {
                return discovery.wasComplete ? nil : [nil]
            }
            var entrySets = discovery.windows.map {
                menuBarAgentEntries(in: $0, agentPID: agentPID, messagingTimeout: messagingTimeout)
            }
            if !discovery.wasComplete { entrySets.append(nil) }
            return entrySets
        }
    }

    /// Settled entries agreed across every matching per-Space bar window on `display`.
    static func menuBarAgentAgreedSettledEntries(
        onDisplay display: CGRect,
        messagingTimeout: Float = defaultMessagingTimeout
    ) -> MenuBarAgentWindow.SettledRead {
        MenuBarAgentWindow.agreedSettledEntries(
            across: menuBarAgentWindowEntrySets(onDisplay: display, messagingTimeout: messagingTimeout)
        )
    }

    /// Lightweight indicator-only scan across matching per-Space bar windows on `display`.
    /// Inspects only `kAXIdentifierAttribute` and indicator frames without descending into status-item owners.
    static func menuBarAgentOverflowIndicators(
        onDisplay display: CGRect,
        messagingTimeout: Float = defaultMessagingTimeout
    ) -> (frames: [CGRect], wasComplete: Bool)? {
        autoreleasepool {
            guard let agentPID = menuBarAgentPID() else { return nil }
            let discovery = menuBarAgentWindows(for: agentPID, onDisplay: display, messagingTimeout: messagingTimeout)
            guard !discovery.windows.isEmpty else { return nil }
            var seen = Set<CGRect>()
            var frames: [CGRect] = []
            var wasComplete = discovery.wasComplete
            for window in discovery.windows {
                guard !Task.isCancelled else { return (frames, false) }
                if !collectOverflowIndicators(in: window, messagingTimeout: messagingTimeout, seen: &seen, frames: &frames) {
                    wasComplete = false
                }
            }
            return (frames, wasComplete)
        }
    }

    private static func collectOverflowIndicators(
        in window: AXUIElement, messagingTimeout: Float, seen: inout Set<CGRect>, frames: inout [CGRect]
    ) -> Bool {
        guard let children = menuBarAgentChildElements(window) else { return false }
        var complete = true
        for child in children {
            guard !Task.isCancelled else { return false }
            AXUIElementSetMessagingTimeout(child, messagingTimeout)
            var value: CFTypeRef?
            switch AXUIElementCopyAttributeValue(child, kAXIdentifierAttribute as CFString, &value) {
            case .success: break
            case .noValue, .attributeUnsupported: continue
            default:
                complete = false
                continue
            }
            guard MenuBarAgentWindow.isOverflowIndicator(identifier: value as? String) else { continue }
            if let rect = frame(of: child), !rect.isEmpty {
                if seen.insert(rect).inserted { frames.append(rect) }
            } else {
                complete = false
            }
        }
        return complete
    }

    /// Rechecks the named control's live frame under the release point. The seat
    /// may move between the press, the release, and this off-main lookup.
    @concurrent
    static func pressMenuBarAgentOverflow(
        at point: CGPoint, on display: CGDirectDisplayID, agentPID: pid_t
    ) async -> MenuBarAgentWindow.OverflowPressResult {
        await MenuBarAgentWindow.retryUnresolvedOverflowPress {
            autoreleasepool {
                pressLiveOverflow(at: point, on: display, agentPID: agentPID)
            }
        }
    }

    /// Expands every collapsed native overflow control (`«`) across all per-Space bar windows on `display`.
    /// Never presses an already-expanded control so it cannot accidentally collapse open items.
    @concurrent
    static func expandCollapsedMenuBarAgentOverflow(
        on display: CGDirectDisplayID
    ) async -> Bool {
        await OverflowExpansionGate.shared.expand(on: display) {
            guard let agentPID = menuBarAgentPID() else { return false }
            let displayBounds = CGDisplayBounds(display)
            let result = await MenuBarAgentWindow.expandCollapsedAcrossWindows(
                windows: {
                    autoreleasepool {
                        let discovery = menuBarAgentWindows(for: agentPID, onDisplay: displayBounds, messagingTimeout: 0.1)
                        var keys: [AXElement?] = discovery.windows.map { window in
                            let wrapped = AXElement(window)
                            wrapped.setMessagingTimeout(0.1)
                            return wrapped
                        }
                        if !discovery.wasComplete { keys.append(nil) }
                        return keys
                    }
                },
                expand: { window in
                    guard let window else { return .lookupUnavailable }
                    return autoreleasepool {
                        expandCollapsedLiveOverflow(in: window.raw, agentPID: agentPID, messagingTimeout: 0.1)
                    }
                }
            )
            return result == .pressed
        }
    }

    private static func pressLiveOverflow(
        at point: CGPoint, on display: CGDirectDisplayID, agentPID: pid_t
    ) -> MenuBarAgentWindow.OverflowPressResult {
        guard menuBarAgentPID() == agentPID else { return .notAtPoint }
        let discovery = menuBarAgentWindows(for: agentPID, onDisplay: CGDisplayBounds(display), messagingTimeout: 0.05)
        // When multiple per-Space windows share a display, AX cannot identify the active Space;
        // return .lookupUnavailable so NativeMenuBarInput replays the click to MenuBarAgent directly.
        guard discovery.wasComplete, discovery.windows.count == 1, let window = discovery.windows.first,
              let children = menuBarAgentChildElements(window)
        else { return .lookupUnavailable }
        var incomplete = false
        for child in children {
            AXUIElementSetMessagingTimeout(child, 0.05)
            var value: CFTypeRef?
            switch AXUIElementCopyAttributeValue(child, kAXIdentifierAttribute as CFString, &value) {
            case .success: break
            case .noValue, .attributeUnsupported: continue
            default:
                incomplete = true
                continue
            }
            guard MenuBarAgentWindow.isOverflowIndicator(identifier: value as? String) else { continue }
            guard let pid = pid(of: child) else {
                incomplete = true
                continue
            }
            guard pid == agentPID else { return .notAtPoint }
            // A window has at most one named overflow control. Do not look for another target if it moved.
            return MenuBarAgentWindow.pressOverflowIndicator(frame: frame(of: child), at: point) {
                AXUIElementPerformAction(child, kAXPressAction as CFString)
            }
        }
        return incomplete ? .lookupUnavailable : .notAtPoint
    }

    private static func expandCollapsedLiveOverflow(
        in window: AXUIElement, agentPID: pid_t, messagingTimeout: Float
    ) -> MenuBarAgentWindow.OverflowPressResult {
        guard let children = menuBarAgentChildElements(window) else { return .lookupUnavailable }
        var incomplete = false
        for child in children {
            AXUIElementSetMessagingTimeout(child, messagingTimeout)
            var value: CFTypeRef?
            switch AXUIElementCopyAttributeValue(child, kAXIdentifierAttribute as CFString, &value) {
            case .success: break
            case .noValue, .attributeUnsupported: continue
            default:
                incomplete = true
                continue
            }
            guard MenuBarAgentWindow.isCollapsedOverflowIndicator(identifier: value as? String) else { continue }
            guard let pid = pid(of: child) else {
                incomplete = true
                continue
            }
            guard pid == agentPID else { return .notAtPoint }
            guard let rect = frame(of: child), !rect.isEmpty else { return .lookupUnavailable }
            guard !Task.isCancelled else { return .notAtPoint }
            // Re-read the identifier immediately before pressing to narrow the race with an external expand.
            var current: CFTypeRef?
            let read = AXUIElementCopyAttributeValue(child, kAXIdentifierAttribute as CFString, &current)
            return MenuBarAgentWindow.pressCollapsedOverflowIndicator(identifierRead: read, identifier: current as? String) {
                AXUIElementPerformAction(child, kAXPressAction as CFString)
            }
        }
        return incomplete ? .lookupUnavailable : .notAtPoint
    }

    private static func menuBarAgentWindow(onDisplay display: CGRect?, messagingTimeout: Float) -> (AXUIElement, pid_t)? {
        guard let pid = menuBarAgentPID() else { return nil }
        return menuBarAgentWindows(for: pid, onDisplay: display, messagingTimeout: messagingTimeout).windows.first.map { ($0, pid) }
    }

    private static func menuBarAgentWindows(
        for pid: pid_t, onDisplay display: CGRect?, messagingTimeout: Float
    ) -> (windows: [AXUIElement], wasComplete: Bool) {
        let agent = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(agent, messagingTimeout)
        guard let windows = copyAttribute(agent, kAXWindowsAttribute) as? [AXUIElement] else {
            return ([], false)
        }
        let candidates = windows.map { window -> MenuBarAgentWindow.WindowCandidate in
            AXUIElementSetMessagingTimeout(window, messagingTimeout)
            let windowFrame = frame(of: window)
            if let display, !MenuBarAgentWindow.frameMatchesDisplay(windowFrame, display: display) {
                return MenuBarAgentWindow.WindowCandidate(frame: windowFrame)
            }
            let identifier = copyAttribute(window, kAXIdentifierAttribute) as? String
            let subrole = copyAttribute(window, kAXSubroleAttribute) as? String
            // Only probe children for non-dialog candidates to avoid extra IPCs on real bar windows.
            let hasChildren = (subrole == kAXDialogSubrole || MenuBarAgentWindow.isRevealShield(identifier: identifier))
                ? nil
                : menuBarAgentChildElements(window).map { !$0.isEmpty }
            return MenuBarAgentWindow.WindowCandidate(
                frame: windowFrame, subrole: subrole, identifier: identifier, hasChildren: hasChildren
            )
        }
        let selection = MenuBarAgentWindow.selectWindows(onDisplay: display, among: candidates)
        return (selection.indices.map { windows[$0] }, !selection.hadUnreadableCandidate)
    }

    /// One Bar per window of MenuBarAgent, or nil when the agent cannot be read. For a diagnostic report:
    /// a bar mid-change is included as it is.
    static func menuBarAgentBars(
        messagingTimeout: Float = defaultMessagingTimeout
    ) -> [MenuBarAgentWindow.Bar]? {
        autoreleasepool {
            guard let agentPID = menuBarAgentPID() else { return nil }
            let agent = AXUIElementCreateApplication(agentPID)
            AXUIElementSetMessagingTimeout(agent, messagingTimeout)
            guard let windows = copyAttribute(agent, kAXWindowsAttribute) as? [AXUIElement] else { return nil }
            return windows.map { window in
                AXUIElementSetMessagingTimeout(window, messagingTimeout)
                return MenuBarAgentWindow.Bar(
                    frame: frame(of: window),
                    entries: menuBarAgentEntries(in: window, agentPID: agentPID, messagingTimeout: messagingTimeout) ?? []
                )
            }
        }
    }

    private static func menuBarAgentEntries(
        in window: AXUIElement, agentPID: pid_t, messagingTimeout: Float
    ) -> [MenuBarAgentWindow.Entry]? {
        guard let childElements = menuBarAgentChildElements(window) else { return nil }
        return childElements.map { child in
            AXUIElementSetMessagingTimeout(child, messagingTimeout)
            let owner = MenuBarAgentWindow.resolvedOwnerPID(of: child, agentPID: agentPID, pid: pid(of:)) { element in
                AXUIElementSetMessagingTimeout(element, messagingTimeout)
                return menuBarAgentChildElements(element)
            }
            let identifier = (owner == nil || owner == agentPID) ? copyAttribute(child, kAXIdentifierAttribute) as? String : nil
            return MenuBarAgentWindow.Entry(
                resolvedOwnerPID: owner,
                agentPID: agentPID,
                frame: frame(of: child),
                agentIdentifier: identifier
            )
        }
    }

    private static func menuBarAgentChildElements(_ element: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) {
        case .success: return value as? [AXUIElement]
        case .noValue, .attributeUnsupported: return []
        default: return nil
        }
    }

    /// The bar as MenuBarAgent draws it right now, or nil when it could not be read or is mid-change.
    static func menuBarAgentSettledEntries(
        onDisplay display: CGRect? = nil,
        messagingTimeout: Float = defaultMessagingTimeout
    ) -> [MenuBarAgentWindow.Entry]? {
        menuBarAgentWindowEntries(onDisplay: display, messagingTimeout: messagingTimeout).flatMap(MenuBarAgentWindow.settled)
    }

    /// See MenuBarAgentWindow.drawnOwners(in:).
    static func menuBarAgentDrawnOwners(
        messagingTimeout: Float = defaultMessagingTimeout
    ) -> Set<pid_t>? {
        menuBarAgentWindowEntries(messagingTimeout: messagingTimeout).flatMap(MenuBarAgentWindow.drawnOwners(in:))
    }
}
