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
    private static let revealShieldIdentifier = "MenuBarRevealShield"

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
                ownerPID: ownerPID,
                frame: frame,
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

        public init(resolvedOwnerPID: pid_t?, agentPID: pid_t, frame: CGRect?, agentIdentifier: String?) {
            self.init(
                ownerPID: resolvedOwnerPID ?? agentPID,
                frame: frame ?? .zero,
                agentIdentifier: agentIdentifier,
                isDepartingPlaceholder: resolvedOwnerPID == agentPID && frame?.size == .zero
                    && !MenuBarAgentWindow.isOverflowIndicator(identifier: agentIdentifier)
            )
        }
    }

    /// Metadata describing one window exposed by MenuBarAgent, used to filter out non-bar
    /// overlays such as MenuBarRevealShield and Command-drag preview windows.
    struct WindowCandidate: Equatable, Sendable {
        let frame: CGRect?
        let subrole: String?
        let identifier: String?
        let hasChildren: Bool?

        init(
            frame: CGRect?,
            subrole: String? = nil,
            identifier: String? = nil,
            hasChildren: Bool? = nil
        ) {
            self.frame = frame
            self.subrole = subrole
            self.identifier = identifier
            self.hasChildren = hasChildren
        }
    }

    static func isRevealShield(identifier: String?) -> Bool {
        identifier == revealShieldIdentifier
    }

    static func frameMatchesDisplay(_ frame: CGRect?, display: CGRect) -> Bool {
        guard let frame, !frame.isEmpty else { return false }
        return display.contains(CGPoint(x: frame.midX, y: frame.midY))
            && abs(frame.minX - display.minX) <= 1
            && abs(frame.maxX - display.maxX) <= 1
    }

    /// Result of reading a display's settled MenuBarAgent bar across per-Space windows.
    public enum SettledRead: Equatable, Sendable {
        case settled([Entry])
        /// Readable per-Space windows on the same display disagreed on drawn layout.
        case disagreed
        case unavailable
    }

    /// Returns settled entries when every per-Space window read on a display succeeded, is settled,
    /// and agrees on drawn layout. Returns `.disagreed` when settled windows diverge so clicks never
    /// aim at an inactive Space's coordinates, even when another Space's read was unavailable.
    public static func agreedSettledEntries(across windowEntrySets: [[Entry]?]?) -> SettledRead {
        guard let windowEntrySets, !windowEntrySets.isEmpty else { return .unavailable }
        var firstSettled: [Entry]?
        var hadUnavailable = false
        for entries in windowEntrySets {
            guard let settled = entries.flatMap(settled) else {
                hadUnavailable = true
                continue
            }
            if let first = firstSettled {
                if settled != first { return .disagreed }
            } else {
                firstSettled = settled
            }
        }
        guard !hadUnavailable, let firstSettled else { return .unavailable }
        return .settled(firstSettled)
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

    /// Aggregates per-window results when expanding collapsed overflow controls across
    /// multiple per-Space MenuBarAgent windows on the same display.
    /// `.actionFailed` outranks `.lookupUnavailable` so an attempted AX action that timed out
    /// is never downgraded into an unresolved retry or replay.
    static func combineOverflowExpansionResults(_ results: [OverflowPressResult]) -> OverflowPressResult {
        guard !results.isEmpty else { return .lookupUnavailable }
        if results.contains(.pressed) { return .pressed }
        if let failure = results.first(where: { if case .actionFailed = $0 { true } else { false } }) {
            return failure
        }
        if results.contains(.lookupUnavailable) { return .lookupUnavailable }
        return .notAtPoint
    }

    /// Expands every collapsed overflow indicator across matching per-Space windows on a display.
    /// Tracks attempted windows by identity so any window that already received `.pressed` or
    /// `.actionFailed` is never pressed a second time during the 16 ms retry of unresolved windows.
    static func expandCollapsedAcrossWindows<Key: Hashable>(
        sleep: () async -> Bool = { (try? await Task.sleep(for: .milliseconds(16))) != nil },
        windows: () -> [Key],
        expand: (Key) -> OverflowPressResult
    ) async -> OverflowPressResult {
        guard !Task.isCancelled else { return .lookupUnavailable }
        var attempted = Set<Key>()
        var recorded: [OverflowPressResult] = []
        let firstKeys = windows()
        var hasUnresolved = firstKeys.isEmpty
        for key in firstKeys {
            let result = expand(key)
            recorded.append(result)
            if isTerminalOverflowAttempt(result) { attempted.insert(key) }
            if result == .lookupUnavailable { hasUnresolved = true }
        }
        guard hasUnresolved, await sleep(), !Task.isCancelled else {
            return combineOverflowExpansionResults(recorded)
        }
        let secondKeys = windows()
        let secondResults = secondKeys.filter { !attempted.contains($0) }.map(expand)
        let priorTerminal = recorded.filter(isTerminalOverflowAttempt)
        let finalResults = priorTerminal + secondResults
        if finalResults.isEmpty {
            return secondKeys.isEmpty ? .lookupUnavailable : combineOverflowExpansionResults(recorded)
        }
        return combineOverflowExpansionResults(finalResults)
    }

    private static func isTerminalOverflowAttempt(_ result: OverflowPressResult) -> Bool {
        switch result {
        case .pressed, .actionFailed: true
        case .lookupUnavailable, .notAtPoint: false
        }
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

    /// Frame-only window selector kept for compatibility. Cannot distinguish `MenuBarRevealShield`
    /// overlays from real bars; live AX reads use `windowIndices(onDisplay:among:)`.
    public static func windowIndex(onDisplay display: CGRect, among frames: [CGRect?]) -> Int? {
        windowIndices(onDisplay: display, among: frames.map { WindowCandidate(frame: $0) }).first
    }

    /// All bar window indices matching `display` (or any display when nil), excluding
    /// `MenuBarRevealShield` and empty `AXUnknown` overlays when real bar windows are present.
    /// On macOS 27.3, a display with multiple Spaces exposes one `AXDialog` bar window per Space.
    static func windowIndices(onDisplay display: CGRect?, among candidates: [WindowCandidate]) -> [Int] {
        selectWindows(onDisplay: display, among: candidates).indices
    }

    /// Result of filtering MenuBarAgent's windows for a display, preserving whether any
    /// candidate could not be classified because its frame, subrole, or children read failed.
    struct WindowSelection: Equatable, Sendable {
        let indices: [Int]
        let hadUnreadableCandidate: Bool
    }

    static func selectWindows(onDisplay display: CGRect?, among candidates: [WindowCandidate]) -> WindowSelection {
        let unreadableFrame = candidates.contains { $0.frame == nil }
        let matching = candidates.indices.filter { index in
            let candidate = candidates[index]
            guard !isRevealShield(identifier: candidate.identifier),
                  let frame = candidate.frame, !frame.isEmpty
            else { return false }
            return display.map { frameMatchesDisplay(frame, display: $0) } ?? true
        }
        let dialogs = matching.filter { candidates[$0].subrole == kAXDialogSubrole }
        if !dialogs.isEmpty {
            let unreadable = unreadableFrame || matching.contains { candidates[$0].subrole == nil }
            return WindowSelection(indices: dialogs, hadUnreadableCandidate: unreadable)
        }
        let populated = matching.filter { candidates[$0].hasChildren == true }
        if !populated.isEmpty {
            let unreadable = unreadableFrame || matching.contains { candidates[$0].hasChildren == nil }
            return WindowSelection(indices: populated, hadUnreadableCandidate: unreadable)
        }
        let fallback = matching.filter { index in
            let candidate = candidates[index]
            return !(candidate.subrole == kAXUnknownSubrole && candidate.hasChildren == false)
        }
        let unreadable = unreadableFrame || matching.contains { index in
            let candidate = candidates[index]
            return candidate.subrole == nil || (candidate.subrole == kAXUnknownSubrole && candidate.hasChildren == nil)
        }
        return WindowSelection(indices: fallback, hadUnreadableCandidate: unreadable)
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
