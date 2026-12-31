//
//  MenuBarLeadingEdgeWatcher.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import Observation
import PlatformRuntimeKit
import ThawAXCore

/// Follows the live left edge of the first visible menu bar item, so overlays
/// like the appearance pill do not lag until the next cache walk.
///
/// One element's position is read off the main actor when MenuBarAgent says the
/// bar changed, and slowly otherwise. The visible run is right-anchored, so any
/// change moves this edge; a failed read counts as a change too. It is read
/// only while something follows the edge; see follow().
@MainActor
@Observable
final class MenuBarLeadingEdgeWatcher {
    /// The first visible item's live left edge, in CG-global points, or nil
    /// when it could not be read. Changes only when the edge moves.
    private(set) var leadingEdge: MenuBarLeadingEdgeSample?

    @ObservationIgnored private weak var appState: AppState?
    @ObservationIgnored private var anchor: LeadingEdgeAnchor?
    @ObservationIgnored private var changes: MenuBarChangeFeed.Follow?
    /// Runs only inside the fast window.
    @ObservationIgnored private var fastPollTask: Task<Void, Never>?
    @ObservationIgnored private let edgeReads = SharedEdgeRead<AXUIElement> { CFEqual($0, $1) }
    @ObservationIgnored private var walkObservation: Task<Void, Never>?
    @ObservationIgnored private var anchorTask: Task<Void, Never>?
    @ObservationIgnored private var followers = LeadingEdgeFollowers()
    /// Bumped to hand followers the current reading again; see expectChange(resending:).
    private var resends = 0
    @ObservationIgnored private let diagLog = DiagLog(category: "MenuBarLeadingEdgeWatcher")
    @ObservationIgnored private let idleGate: IdleGate
    @ObservationIgnored private var idleGateSubscription: AnyCancellable?
    @ObservationIgnored private let findAnchor: AnchorFinder

    /// Finds the element to poll among pid's status items: the one nearest x on screen.
    typealias AnchorFinder = @MainActor (_ pid: pid_t, _ x: CGFloat, _ screen: CGRect) async -> LeadingEdgeAnchor?

    /// How often an idle bar is read, for a move MenuBarAgent did not announce.
    static nonisolated let pollInterval = Duration.seconds(3)

    /// The interval while the bar is changing, so a follower tracks a reflow within a few frames.
    static nonisolated let fastPollInterval = Duration.milliseconds(60)

    /// How long fast polling lasts after the last sign of change; a reflow lands in several steps.
    static nonisolated let fastPollWindow = Duration.seconds(2)

    @ObservationIgnored private(set) var fastPollUntil: ContinuousClock.Instant?

    /// The wait before the next poll: fast inside the window after a change, idle otherwise.
    static nonisolated func pollInterval(
        now: ContinuousClock.Instant,
        fastUntil: ContinuousClock.Instant?
    ) -> Duration {
        guard let fastUntil, now < fastUntil else { return pollInterval }
        return fastPollInterval
    }

    init(idleGate: IdleGate = .shared, findAnchor: @escaping AnchorFinder = MenuBarLeadingEdgeWatcher.nearestAnchor) {
        self.idleGate = idleGate
        self.findAnchor = findAnchor
        idleGateSubscription = idleGate.subscribe { [weak self] mayRun in
            self?.idleGateChanged(mayRun: mayRun)
        }
    }

    deinit {
        fastPollTask?.cancel()
        walkObservation?.cancel()
        anchorTask?.cancel()
    }

    func performSetup(with appState: AppState) {
        self.appState = appState
        walkObservation = Task { @MainActor [weak self] in
            let itemManager = appState.itemManager
            // A walk may have changed which item is first.
            for await _ in Observations({ itemManager.managedItems.map(\.tag) }) {
                self?.refindAnchor()
                self?.expectChange()
            }
        }
    }

    /// Whether the edge is being polled, which it is only while followed and the displays are awake.
    var isPolling: Bool {
        changes != nil
    }

    /// Calls onEdge with each reading of leadingEdge until the returned token
    /// is cancelled or released. The first follower starts polling with a read
    /// at once and a fast window; the last one to leave stops it and clears
    /// leadingEdge, so the next follower never sees a reading from before
    /// polling stopped.
    func follow(_ onEdge: @escaping @MainActor (MenuBarLeadingEdgeSample) -> Void) -> AnyCancellable {
        let id = UUID()
        if followers.add(id) == .start, idleGate.mayRunIdleWork {
            fastPollUntil = .now + Self.fastPollWindow
            startPolling(readingFirst: true)
        }
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            for await (edge, _) in Observations({ (self.leadingEdge, self.resends) }) {
                guard let edge else { continue }
                onEdge(edge)
            }
        }
        return AnyCancellable { [weak self] in
            task.cancel()
            self?.unfollow(id)
        }
    }

    private func unfollow(_ id: UUID) {
        guard followers.remove(id) == .stop else { return }
        stopPolling()
        leadingEdge = nil
    }

    /// Followers stay while the displays sleep; only the reads stop, and the first one after waking comes at once.
    private func idleGateChanged(mayRun: Bool) {
        guard followers.isFollowed else { return }
        if mayRun {
            fastPollUntil = .now + Self.fastPollWindow
            startPolling(readingFirst: true)
        } else {
            stopPolling()
        }
    }

    private func startPolling(readingFirst: Bool = false) {
        if changes == nil {
            changes = MenuBarChanges.feed.follow(every: Self.pollInterval) { [weak self] in await self?.poll() }
        }
        startFastPolling(readingFirst: readingFirst)
    }

    private func stopPolling() {
        changes?.end()
        changes = nil
        fastPollTask?.cancel()
        fastPollTask = nil
        edgeReads.forget()
    }

    private func startFastPolling(readingFirst: Bool = false) {
        fastPollTask?.cancel()
        fastPollTask = Task { @MainActor [weak self] in
            if readingFirst {
                await self?.poll()
            }
            while !Task.isCancelled, let self,
                  Self.pollInterval(now: .now, fastUntil: fastPollUntil) == Self.fastPollInterval
            {
                try? await Task.sleep(for: Self.fastPollInterval, tolerance: Self.fastPollInterval / 5)
                guard !Task.isCancelled else { return }
                await poll()
            }
            guard !Task.isCancelled else { return }
            self?.fastPollTask = nil
        }
    }

    /// Polls fast for a short while because the bar is about to change, such as on a reveal or hide.
    /// Restarts the loop so the first fast read does not wait out an idle sleep.
    /// With no follower it only notes the window and does not start polling.
    ///
    /// resending also hands followers the current reading again. A follower holds a reading back
    /// while a reveal or hide is in flight, and the edge has often stopped moving by the time the
    /// transition ends, so without this the reading it held back is never repeated.
    func expectChange(resending: Bool = false) {
        if resending {
            resends &+= 1
        }
        let wasFast = fastPollUntil.map { ContinuousClock.now < $0 } ?? false
        fastPollUntil = .now + Self.fastPollWindow
        if !wasFast, isPolling {
            startFastPolling()
        }
    }

    private func poll() async {
        guard let anchor else {
            // A search in flight is left to finish: one slower than the poll interval would otherwise never land.
            if anchorTask == nil {
                refindAnchor()
            }
            return
        }
        let edge = anchor.isOwnProcess
            ? Self.position(of: anchor.element, within: anchor.screen, timeout: 0.25)
            : await edgeReads.value(for: anchor.element) { await Self.read(anchor) }
        // A read that outlived its poll or the last follower would overwrite a newer edge for the next one.
        guard !Task.isCancelled, followers.isFollowed, let current = self.anchor,
              current.screen == anchor.screen, CFEqual(current.element, anchor.element)
        else { return }
        if edge == nil, anchorTask == nil {
            // The anchor left the bar or was re-created: find it again, and
            // report the change so followers re-measure. As above, a search in flight is left to finish.
            refindAnchor()
        }
        let sample = edge.map { MenuBarLeadingEdgeSample(x: $0, screenFrame: anchor.screen) }
        if let sample, let previous = leadingEdge,
           sample.screenFrame == previous.screenFrame, abs(sample.x - previous.x) < 1
        {
            return
        }
        guard sample != leadingEdge else { return }
        diagLog.debug("leading edge moved \(leadingEdge.map { "\(Int($0.x))" } ?? "nil") → \(edge.map { "\(Int($0))" } ?? "nil")")
        leadingEdge = sample
        // One move is usually the first of several.
        fastPollUntil = .now + Self.fastPollWindow
        if fastPollTask == nil {
            startFastPolling()
        }
    }

    /// Picks the element to watch: of the first visible item's owner, the
    /// on-screen child nearest the cached bounds. Nearest rather than
    /// leftmost, because one owner (MenuBarAgent) hosts many items.
    private func refindAnchor() {
        anchorTask?.cancel()
        anchorTask = nil
        // Only a poll reads the anchor, so without one it is dropped unsearched; the first poll finds it again.
        guard isPolling else {
            anchor = nil
            return
        }
        guard let appState else { return }
        let controller = appState.menuBarManager.sectionController
        let visible = appState.itemInventory.managedItems.filter { item in
            Self.anchorsEdge(
                width: item.bounds.width,
                isVisibleControlItem: item.tag.matchesVisibleControlItem,
                isOnScreen: item.isOnScreen && !item.isFoldedBehindNativeOverflow,
                isInVisibleSection: controller.section(for: item) == .visible
            )
        }
        // Seated items only: an item parked at the x == -1 sentinel would
        // sort first, sit on no screen and leave the edge unwatched.
        let screenFrames = NSScreen.screens.map(\.cgFrame)
        let seated = visible.compactMap { item in
            MenuBarItemGeometry.barScreen(holding: item.bounds, among: screenFrames).map { (item: item, screen: $0) }
        }
        guard let first = seated.min(by: { $0.item.bounds.minX < $1.item.bounds.minX }) else {
            anchor = nil
            return
        }
        let screen = first.screen
        let pid = first.item.sourcePID ?? first.item.ownerPID
        let expected = first.item.bounds.minX
        anchorTask = Task { [weak self, findAnchor] in
            let found = await findAnchor(pid, expected, screen)
            guard !Task.isCancelled else { return }
            self?.anchor = found
            self?.anchorTask = nil
        }
    }

    /// Whether an item's frame can mark the bar's leading edge. The Thaw icon is the
    /// leftmost visible item on most bars and does not always report itself
    /// on screen, so it is taken on its width alone.
    static nonisolated func anchorsEdge(width: CGFloat, isVisibleControlItem: Bool, isOnScreen: Bool, isInVisibleSection: Bool) -> Bool {
        width > 0 && (isVisibleControlItem || (isOnScreen && isInVisibleSection))
    }

    // MARK: Accessibility

    static func nearestAnchor(of pid: pid_t, to x: CGFloat, within screen: CGRect) async -> LeadingEdgeAnchor? {
        // Thaw's own elements are answered in-process by AppKit, which is not thread-safe.
        AXPrimitives.isOwnProcess(pid)
            ? findNearestChild(of: pid, to: x, within: screen)
            : await nearestChild(of: pid, to: x, within: screen)
    }

    @concurrent
    private static nonisolated func read(_ anchor: LeadingEdgeAnchor) async -> CGFloat? {
        position(of: anchor.element, within: anchor.screen, timeout: 0.25)
    }

    @concurrent
    private static nonisolated func nearestChild(
        of pid: pid_t,
        to x: CGFloat,
        within screen: CGRect
    ) async -> LeadingEdgeAnchor? {
        findNearestChild(of: pid, to: x, within: screen)
    }

    private static nonisolated func findNearestChild(
        of pid: pid_t,
        to x: CGFloat,
        within screen: CGRect
    ) -> LeadingEdgeAnchor? {
        guard let bar = AXPrimitives.extrasMenuBar(pid: pid) else {
            return nil
        }
        return AXPrimitives.children(of: bar)
            .compactMap { child in position(of: child, within: screen, timeout: AXPrimitives.defaultMessagingTimeout).map { (child, abs($0 - x)) } }
            .min { $0.1 < $1.1 }
            .map { LeadingEdgeAnchor(element: $0.0, screen: screen) }
    }

    /// The element's left edge, when it is on screen within screen.
    /// Concealed items report a position at or left of the screen's edge.
    static nonisolated func position(of element: AXUIElement, within screen: CGRect, timeout: Float) -> CGFloat? {
        guard let point = AXPrimitives.position(of: element, messagingTimeout: timeout),
              point.x != MenuBarItemGeometry.transientSentinelX,
              point.x > screen.minX, screen.contains(point),
              point.y - screen.minY <= MenuBarItem.maxBarBandMidY
        else {
            return nil
        }
        return point.x
    }
}

/// The authored Visible section's edge, not the edge of a revealed section.
nonisolated struct MenuBarLeadingEdgeSample: Equatable, Sendable {
    let x: CGFloat
    let screenFrame: CGRect
}

/// The watched element and the screen it sits on.
nonisolated struct LeadingEdgeAnchor: @unchecked Sendable {
    // AXUIElement is an immutable CF handle, safe to use from any thread.
    let element: AXUIElement
    let screen: CGRect

    /// Whether the element belongs to Thaw, whose own AX reads must stay on the main thread.
    var isOwnProcess: Bool {
        AXPrimitives.pid(of: element).map(AXPrimitives.isOwnProcess) ?? false
    }
}

extension NSScreen {
    /// The screen's frame in top-left CG-global coordinates, the space the
    /// window server and menu bar item bounds use.
    var cgFrame: CGRect {
        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? frame.maxY
        return CGRect(x: frame.minX, y: primaryMaxY - frame.maxY, width: frame.width, height: frame.height)
    }

    /// cgRect, from top-left CG-global coordinates into the bottom-left
    /// Cocoa-global ones windows are placed in, or nil with no screens. Both
    /// share the primary display's left origin and differ only by a flip about
    /// its height.
    static func cocoaRect(fromCG cgRect: CGRect) -> CGRect? {
        guard let primaryMaxY = screens.first?.frame.maxY else { return nil }
        return CGRect(x: cgRect.minX, y: primaryMaxY - cgRect.maxY, width: cgRect.width, height: cgRect.height)
    }
}

/// One follower's token, held only while the follower wants readings, so a
/// panel can stop following without tearing down its other subscriptions.
@MainActor
final class LeadingEdgeFollow {
    private var token: AnyCancellable?
    private let onEdge: @MainActor (MenuBarLeadingEdgeSample) -> Void

    init(onEdge: @escaping @MainActor (MenuBarLeadingEdgeSample) -> Void) {
        self.onEdge = onEdge
    }

    /// Follows watcher while wanted. With no watcher, or when not wanted, the token is released.
    func update(_ watcher: MenuBarLeadingEdgeWatcher?, wanted: Bool) {
        guard let watcher, wanted else {
            token = nil
            return
        }
        if token == nil {
            token = watcher.follow(onEdge)
        }
    }
}
