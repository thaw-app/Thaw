//
//  MenuBarAgentWindow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import ApplicationServices
import CoreGraphics

/// What MenuBarAgent's own window says is drawn on the menu bar.
///
/// The window has one child per item on the bar, Apple's and other apps' alike, and the element
/// inside each child belongs to the app that owns the item. One read of one process therefore
/// says which apps have something on the bar, without asking any of them. Hidden items are not
/// in it.
public enum MenuBarAgentWindow {
    private static let overflowIdentifier = "menu-bar-overflow-indicator"

    public struct Entry: Equatable, Sendable {
        public let ownerPID: pid_t
        public let frame: CGRect
        /// Only MenuBarAgent's own controls are asked for an identifier.
        public let agentIdentifier: String?
        public let isDepartingPlaceholder: Bool

        public var isOverflowIndicator: Bool { MenuBarAgentWindow.isOverflowIndicator(identifier: agentIdentifier) }
        public var isExpandedOverflowIndicator: Bool { agentIdentifier == "menu-bar-overflow-indicator-expanded" }

        public init(ownerPID: pid_t, frame: CGRect, isOverflowIndicator: Bool = false, isDepartingPlaceholder: Bool = false) {
            self.init(
                ownerPID: ownerPID, frame: frame,
                agentIdentifier: isOverflowIndicator ? MenuBarAgentWindow.overflowIdentifier : nil,
                isDepartingPlaceholder: isDepartingPlaceholder
            )
        }

        public init(ownerPID: pid_t, frame: CGRect, agentIdentifier: String?, isDepartingPlaceholder: Bool = false) {
            self.ownerPID = ownerPID
            self.frame = frame
            self.agentIdentifier = agentIdentifier
            self.isDepartingPlaceholder = isDepartingPlaceholder
        }

        init(resolvedOwnerPID: pid_t?, agentPID: pid_t, frame: CGRect?, agentIdentifier: String?) {
            self.init(
                ownerPID: resolvedOwnerPID ?? agentPID,
                frame: frame ?? .zero,
                agentIdentifier: agentIdentifier,
                isDepartingPlaceholder: resolvedOwnerPID == agentPID && frame?.size == .zero
                    && !MenuBarAgentWindow.isOverflowIndicator(identifier: agentIdentifier)
            )
        }
    }

    /// Whether identifier names the agent's overflow control. On macOS 27.3 the control is a child of the window
    /// of each display whose bar overflows, while the extras bar lists only the focused display's. Its identifier
    /// is menu-bar-overflow-indicator, with a suffix while the items behind it are shown.
    public static func isOverflowIndicator(identifier: String?) -> Bool {
        identifier?.hasPrefix(overflowIdentifier) ?? false
    }

    /// Whether identifier names the collapsed native overflow control (not already expanded).
    public static func isCollapsedOverflowIndicator(identifier: String?) -> Bool {
        identifier == "menu-bar-overflow-indicator"
    }

    public enum OverflowPressResult: Equatable, Sendable {
        case pressed
        case notAtPoint
        case lookupUnavailable
        case actionFailed(AXError)
    }

    static func retryUnresolvedOverflowPress(_ attempt: () -> OverflowPressResult) async -> OverflowPressResult {
        guard !Task.isCancelled else { return .lookupUnavailable }
        let result = attempt()
        // Only retry before an action could have run. Read the new hierarchy instead of reusing the element.
        guard result == .lookupUnavailable, (try? await Task.sleep(for: .milliseconds(16))) != nil else { return result }
        return attempt()
    }

    /// Only invoke AXPress for the named control's live frame. An unreadable or unplaced frame is not a miss.
    static func pressOverflowIndicator(frame: CGRect?, at point: CGPoint, perform: () -> AXError) -> OverflowPressResult {
        guard let frame, !frame.isEmpty else { return .lookupUnavailable }
        guard frame.contains(point) else { return .notAtPoint }
        let error = perform()
        return error == .success ? .pressed : .actionFailed(error)
    }

    /// Presses the collapsed control after re-reading its identifier. A failed read can be retried; a control that
    /// expanded in the meantime is left alone, since pressing it would collapse the items behind it.
    static func pressCollapsedOverflowIndicator(identifierRead: AXError, identifier: String?, perform: () -> AXError) -> OverflowPressResult {
        guard identifierRead == .success else { return .lookupUnavailable }
        guard isCollapsedOverflowIndicator(identifier: identifier) else { return .notAtPoint }
        let error = perform()
        return error == .success ? .pressed : .actionFailed(error)
    }

    /// The frames of the overflow controls among entries.
    public static func overflowIndicatorFrames(in entries: [Entry]) -> [CGRect] {
        entries.filter { $0.isOverflowIndicator && !$0.frame.isEmpty }.map(\.frame)
    }

    /// Whether an overflow control among entries has no usable frame: it is there, and where is not known.
    /// A read that holds one cannot say the control is clear of anything.
    public static func hasUnplacedOverflowIndicator(in entries: [Entry]) -> Bool {
        entries.contains { $0.isOverflowIndicator && $0.frame.isEmpty }
    }

    /// One of the agent's windows: a display's bar, and what is drawn on it.
    public struct Bar: Equatable, Sendable {
        /// The window's frame, or nil when it could not be read.
        public let frame: CGRect?
        public let entries: [Entry]

        public init(frame: CGRect?, entries: [Entry]) {
            self.frame = frame
            self.entries = entries
        }
    }

    /// The apps with an item drawn on the bar, or nil when the read cannot be trusted.
    ///
    /// While an item leaves, the window keeps an empty child for it for a moment: no owner of its
    /// own and no size. A read that holds one was taken mid-change, and so was an empty one.
    public static func drawnOwners(in entries: [Entry]) -> Set<pid_t>? {
        settled(entries).map { Set($0.map(\.ownerPID)) }
    }

    /// The entries as given when they describe a bar at rest, or nil when the read was empty or
    /// taken mid-change. Two settled reads that are equal describe a bar that has not moved.
    public static func settled(_ entries: [Entry]) -> [Entry]? {
        guard !entries.isEmpty,
              entries.allSatisfy({ $0.frame.width > 0 && $0.frame.height > 0 })
        else { return nil }
        return entries
    }

    /// MenuBarAgent can list the moving icon's window first during a Command-drag.
    /// Only the bar spans the display. Allow a point of rounding at either end.
    public static func windowIndex(onDisplay display: CGRect, among frames: [CGRect?]) -> Int? {
        frames.firstIndex { frame in
            guard let frame else { return false }
            return display.contains(CGPoint(x: frame.midX, y: frame.midY))
                && abs(frame.minX - display.minX) <= 1
                && abs(frame.maxX - display.maxX) <= 1
        }
    }

    /// The process that owns the item inside one child of the window, or the agent if the owner cannot be read.
    public static func ownerPID<Element>(
        of child: Element,
        agentPID: pid_t,
        pid: (Element) -> pid_t?,
        children: (Element) -> [Element]
    ) -> pid_t {
        resolvedOwnerPID(of: child, agentPID: agentPID, pid: pid) { children($0) } ?? agentPID
    }

    /// A failed read must not turn a zero-size item into a confirmed departing placeholder.
    ///
    /// The wrappers around an item belong to the agent, and the first element that does not is the
    /// item itself. The descent stops there and asks that element nothing. An item of this app's own
    /// is answered in-process, on the calling thread, and AppKit's accessibility is main-thread only:
    /// asking it for its children from a background walk crashed the app.
    static func resolvedOwnerPID<Element>(
        of child: Element,
        agentPID: pid_t,
        pid: (Element) -> pid_t?,
        children: (Element) -> [Element]?
    ) -> pid_t? {
        var element = child
        while true {
            guard let owner = pid(element) else { return nil }
            guard owner == agentPID else { return owner }
            guard let children = children(element) else { return nil }
            guard let next = children.first else { return agentPID }
            element = next
        }
    }
}

public extension AXPrimitives {
    /// One entry per child of MenuBarAgent's window, or nil when the agent or its window cannot be read.
    /// The window is the agent's first, which can be any display's bar, unless display names the bar to read.
    static func menuBarAgentWindowEntries(
        onDisplay display: CGRect? = nil,
        messagingTimeout: Float = defaultMessagingTimeout
    ) -> [MenuBarAgentWindow.Entry]? {
        autoreleasepool {
            guard let (window, agentPID) = menuBarAgentWindow(onDisplay: display, messagingTimeout: messagingTimeout) else { return nil }
            return menuBarAgentEntries(in: window, agentPID: agentPID)
        }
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

    /// Expands macOS's native overflow control (`«`) on `display` when it is currently collapsed.
    /// Never presses an already-expanded control so it cannot accidentally collapse open items.
    @concurrent
    static func expandCollapsedMenuBarAgentOverflow(
        on display: CGDirectDisplayID
    ) async -> Bool {
        await OverflowExpansionGate.shared.expand(on: display) {
            let result = await MenuBarAgentWindow.retryUnresolvedOverflowPress {
                autoreleasepool {
                    expandCollapsedLiveOverflow(on: display)
                }
            }
            return result == .pressed
        }
    }

    private static func pressLiveOverflow(
        at point: CGPoint, on display: CGDirectDisplayID, agentPID: pid_t
    ) -> MenuBarAgentWindow.OverflowPressResult {
        guard menuBarAgentPID() == agentPID else { return .notAtPoint }
        guard let window = menuBarAgentWindow(for: agentPID, onDisplay: CGDisplayBounds(display), messagingTimeout: 0.05),
              let children = menuBarAgentChildElements(window)
        else { return .lookupUnavailable }

        var incomplete = false
        for child in children {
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
        on display: CGDirectDisplayID
    ) -> MenuBarAgentWindow.OverflowPressResult {
        guard let agentPID = menuBarAgentPID(),
              let window = menuBarAgentWindow(for: agentPID, onDisplay: CGDisplayBounds(display), messagingTimeout: 0.1),
              let children = menuBarAgentChildElements(window)
        else { return .lookupUnavailable }

        var incomplete = false
        for child in children {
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
        return menuBarAgentWindow(for: pid, onDisplay: display, messagingTimeout: messagingTimeout).map { ($0, pid) }
    }

    private static func menuBarAgentWindow(for pid: pid_t, onDisplay display: CGRect?, messagingTimeout: Float) -> AXUIElement? {
        let agent = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(agent, messagingTimeout)
        let windows = copyAttribute(agent, kAXWindowsAttribute) as? [AXUIElement] ?? []
        let index = display.map { MenuBarAgentWindow.windowIndex(onDisplay: $0, among: windows.map(frame(of:))) } ?? windows.indices.first
        return index.map { windows[$0] }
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
                MenuBarAgentWindow.Bar(frame: frame(of: window), entries: menuBarAgentEntries(in: window, agentPID: agentPID))
            }
        }
    }

    private static func menuBarAgentEntries(in window: AXUIElement, agentPID: pid_t) -> [MenuBarAgentWindow.Entry] {
        children(of: window).map { child in
            let owner = MenuBarAgentWindow.resolvedOwnerPID(of: child, agentPID: agentPID, pid: pid(of:), children: menuBarAgentChildElements)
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

/// Serializes programmatic native-overflow expansions per display so concurrent click attempts
/// cannot both observe a collapsed chevron and press it twice. The in-flight task is shared across
/// concurrent waiters on the same display, and is cancelled only once every waiter has been, so one
/// waiter cancelling does not abort an expansion another still relies on. A cancelled flight takes no
/// new waiters; the next caller starts its own, which waits for the cancelled one to end before pressing.
actor OverflowExpansionGate {
    static let shared = OverflowExpansionGate()

    private struct Flight {
        let id: UInt64
        let task: Task<Bool, Never>
        var waiters: Int
    }

    private var inFlight: [CGDirectDisplayID: Flight] = [:]
    private var lastPress: [CGDirectDisplayID: Flight] = [:]
    private var nextID: UInt64 = 0

    func expand(
        on display: CGDirectDisplayID,
        perform: @escaping @Sendable () async -> Bool
    ) async -> Bool {
        guard !Task.isCancelled else { return false }
        let flight: Flight
        if let current = inFlight[display] {
            inFlight[display]?.waiters += 1
            flight = current
        } else {
            nextID += 1
            let id = nextID
            let previous = lastPress[display]?.task
            let task = Task {
                defer { self.finish(display, id) }
                _ = await previous?.value
                guard !Task.isCancelled else { return false }
                return await perform()
            }
            flight = Flight(id: id, task: task, waiters: 1)
            inFlight[display] = flight
            lastPress[display] = flight
        }
        // The press runs in its own task, which a waiter's cancellation doesn't reach by itself.
        return await withTaskCancellationHandler {
            await flight.task.value
        } onCancel: {
            Task { await self.leave(display, flight.id) }
        }
    }

    func waiters(on display: CGDirectDisplayID) -> Int {
        inFlight[display]?.waiters ?? 0
    }

    private func leave(_ display: CGDirectDisplayID, _ id: UInt64) {
        guard var flight = inFlight[display], flight.id == id else { return }
        flight.waiters -= 1
        if flight.waiters == 0 {
            inFlight[display] = nil
            flight.task.cancel()
        } else {
            inFlight[display] = flight
        }
    }

    private func finish(_ display: CGDirectDisplayID, _ id: UInt64) {
        if inFlight[display]?.id == id { inFlight[display] = nil }
        if lastPress[display]?.id == id { lastPress[display] = nil }
    }
}
