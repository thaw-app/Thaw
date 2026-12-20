//
//  MenuBarAgentWindowTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import ApplicationServices
import CoreGraphics
import Testing
@testable import ThawAXCore

struct MenuBarAgentWindowTests {
    private func entry(_ pid: pid_t, x: CGFloat = 100, width: CGFloat = 24) -> MenuBarAgentWindow.Entry {
        .init(ownerPID: pid, frame: CGRect(x: x, y: 0, width: width, height: 30))
    }

    @Test
    func `names each app once, however many items it has on the bar`() {
        let owners = MenuBarAgentWindow.drawnOwners(in: [entry(10), entry(10, x: 140), entry(20), entry(30)])
        #expect(owners == [10, 20, 30])
    }

    @Test
    func `finds the overflow control by its identifier, also while the items behind it are shown`() {
        #expect(MenuBarAgentWindow.isOverflowIndicator(identifier: "menu-bar-overflow-indicator"))
        #expect(MenuBarAgentWindow.isOverflowIndicator(identifier: "menu-bar-overflow-indicator-expanded"))
        #expect(!MenuBarAgentWindow.isOverflowIndicator(identifier: "com.apple.menuextra.clock"))
        #expect(!MenuBarAgentWindow.isOverflowIndicator(identifier: nil))
        #expect(MenuBarAgentWindow.isCollapsedOverflowIndicator(identifier: "menu-bar-overflow-indicator"))
        #expect(!MenuBarAgentWindow.isCollapsedOverflowIndicator(identifier: "menu-bar-overflow-indicator-expanded"))
        #expect(!MenuBarAgentWindow.isCollapsedOverflowIndicator(identifier: nil))

        let arrows = MenuBarAgentWindow.Entry(
            ownerPID: 1, frame: CGRect(x: 855.5, y: 1, width: 18, height: 27), agentIdentifier: "menu-bar-overflow-indicator-expanded"
        )
        let leaving = MenuBarAgentWindow.Entry(ownerPID: 1, frame: .zero, isOverflowIndicator: true)
        #expect(leaving == MenuBarAgentWindow.Entry(ownerPID: 1, frame: .zero, agentIdentifier: "menu-bar-overflow-indicator"))
        #expect(arrows.isExpandedOverflowIndicator)
        #expect(!leaving.isExpandedOverflowIndicator)
        #expect(MenuBarAgentWindow.overflowIndicatorFrames(in: [entry(10), arrows, leaving]) == [arrows.frame])
        #expect(MenuBarAgentWindow.hasUnplacedOverflowIndicator(in: [entry(10), leaving]))
        #expect(!MenuBarAgentWindow.hasUnplacedOverflowIndicator(in: [entry(10), arrows]))
    }

    @Test
    func `a native chevron click follows a small move only if the live control still contains the release`() {
        let release = CGPoint(x: 1720, y: 28)
        let seat = CGRect(x: 1711, y: 1, width: 18, height: 53)
        let frames: [CGRect?] = [seat, seat.offsetBy(dx: 1, dy: 0), seat.offsetBy(dx: 10, dy: 0), nil, .zero]
        let outcomes: [MenuBarAgentWindow.OverflowPressResult] = [.pressed, .pressed, .notAtPoint, .lookupUnavailable, .lookupUnavailable]
        var actions = 0
        for (frame, expected) in zip(frames, outcomes) {
            let result = MenuBarAgentWindow.pressOverflowIndicator(frame: frame, at: release) {
                actions += 1
                return .success
            }
            #expect(result == expected)
        }
        #expect(actions == 2)
        #expect(MenuBarAgentWindow.pressOverflowIndicator(frame: seat, at: release) { .cannotComplete } == .actionFailed(.cannotComplete))
    }

    @Test(arguments: [
        [MenuBarAgentWindow.OverflowPressResult.lookupUnavailable, .pressed],
        [.lookupUnavailable, .notAtPoint],
        [.lookupUnavailable, .lookupUnavailable],
        [.notAtPoint],
        [.actionFailed(.cannotComplete)],
    ])
    func `only an incomplete lookup is retried, and only once`(outcomes: [MenuBarAgentWindow.OverflowPressResult]) async {
        var results = outcomes.makeIterator()
        var attempts = 0
        let result = await MenuBarAgentWindow.retryUnresolvedOverflowPress {
            attempts += 1
            return results.next() ?? .pressed
        }
        #expect(attempts == outcomes.count)
        #expect(result == outcomes.last)
    }

    @Test
    func `counts a one point divider as drawn`() {
        #expect(MenuBarAgentWindow.drawnOwners(in: [entry(10, width: 1), entry(20)]) == [10, 20])
    }

    @Test
    func `refuses a read holding the empty child a departing item leaves behind`() {
        let leaving = MenuBarAgentWindow.Entry(ownerPID: 1, frame: .zero)
        #expect(MenuBarAgentWindow.drawnOwners(in: [entry(10), leaving, entry(20)]) == nil)
    }

    @Test
    func `two reads of a bar that has not moved are equal, and a moved item makes them differ`() {
        let bar = [entry(10, x: 100), entry(20, x: 140)]
        #expect(MenuBarAgentWindow.settled(bar) == MenuBarAgentWindow.settled([entry(10, x: 100), entry(20, x: 140)]))
        #expect(MenuBarAgentWindow.settled(bar) != MenuBarAgentWindow.settled([entry(10, x: 100), entry(20, x: 141)]))
        #expect(MenuBarAgentWindow.settled(bar) != MenuBarAgentWindow.settled([entry(10, x: 100)]))
    }

    @Test
    func `a read taken mid-change is not a settled bar`() {
        #expect(MenuBarAgentWindow.settled([entry(10), .init(ownerPID: 1, frame: .zero)]) == nil)
        #expect(MenuBarAgentWindow.settled([]) == nil)
    }

    @Test
    func `picks the window on the named display, whatever order the agent lists them in`() {
        let main = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let left = CGRect(x: -2048, y: 0, width: 2048, height: 1152)
        let bars: [CGRect?] = [CGRect(x: -2048, y: 0, width: 2048, height: 30), CGRect(x: 0, y: 0, width: 1920, height: 30)]
        #expect(MenuBarAgentWindow.windowIndex(onDisplay: main, among: bars) == 1)
        #expect(MenuBarAgentWindow.windowIndex(onDisplay: left, among: bars) == 0)
    }

    @Test
    func `a Command-drag window cannot replace the bar or move its leading edge`() {
        let display = CGRect(x: 0, y: 0, width: 2992, height: 1934)
        let bar = CGRect(x: 0, y: 0, width: 2992, height: 56)
        let icon = CGRect(x: 2261, y: 0, width: 72, height: 56)
        #expect(MenuBarAgentWindow.windowIndex(onDisplay: display, among: [icon, bar]) == 1)
        #expect(MenuBarAgentWindow.windowIndex(onDisplay: display, among: [bar, icon]) == 0)
        #expect(MenuBarAgentWindow.windowIndex(onDisplay: display, among: [icon, nil]) == nil)
    }

    @Test
    func `the bar may round at either edge on a vertically stacked display`() {
        let upper = CGRect(x: -320, y: -1080, width: 1920, height: 1080)
        let lowerBar = CGRect(x: -320, y: 0, width: 1920, height: 30)
        let upperBar = CGRect(x: -319.5, y: -1080, width: 1919, height: 30)
        #expect(MenuBarAgentWindow.windowIndex(onDisplay: upper, among: [lowerBar, upperBar]) == 1)
    }

    @Test
    func `finds no window for a display without a bar, or among frames that could not be read`() {
        let main = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        #expect(MenuBarAgentWindow.windowIndex(onDisplay: main, among: [CGRect(x: -2048, y: 0, width: 2048, height: 30)]) == nil)
        #expect(MenuBarAgentWindow.windowIndex(onDisplay: main, among: [nil]) == nil)
        #expect(MenuBarAgentWindow.windowIndex(onDisplay: main, among: []) == nil)
    }

    @Test
    func `refuses an empty read`() {
        #expect(MenuBarAgentWindow.drawnOwners(in: []) == nil)
    }

    /// A stand-in for an accessibility element: who owns it and what is under it.
    private final class Node {
        let pid: pid_t?
        let kids: [Node]?
        var wasAskedForChildren = false
        init(_ pid: pid_t?, _ kids: [Node]? = []) {
            self.pid = pid
            self.kids = kids
        }
    }

    private func owner(of child: Node, agent: pid_t = 1) -> pid_t? {
        MenuBarAgentWindow.resolvedOwnerPID(of: child, agentPID: agent, pid: { $0.pid }, children: {
            $0.wasAskedForChildren = true
            return $0.kids
        })
    }

    @Test
    func `the owner is the first element under the wrappers that is not the agent's`() {
        let button = Node(42)
        #expect(owner(of: Node(1, [Node(1, [button])])) == 42)
    }

    @Test
    func `the item itself is never asked for its children`() {
        // An item of this app's own is answered on the calling thread; asking it anything from a background walk crashed.
        let inside = Node(42)
        let button = Node(42, [inside])
        let wrapper = Node(1, [button])
        #expect(owner(of: wrapper) == 42)
        #expect(wrapper.wasAskedForChildren)
        #expect(!button.wasAskedForChildren)
        #expect(!inside.wasAskedForChildren)
    }

    @Test
    func `one of Apple's own items, owned by the agent all the way down, belongs to the agent`() {
        #expect(owner(of: Node(1, [Node(1, [Node(1)])])) == 1)
    }

    @Test
    func `a child that is itself another app's element is that app's`() {
        let child = Node(42, [Node(7)])
        #expect(owner(of: child) == 42)
        #expect(!child.wasAskedForChildren)
    }

    @Test
    func `the public lookup returns a process ID and falls back to the agent on a failed read`() {
        func lookup(_ child: Node) -> pid_t {
            MenuBarAgentWindow.ownerPID(of: child, agentPID: 1, pid: { $0.pid }, children: { $0.kids ?? [] })
        }
        #expect(lookup(Node(1, [Node(42)])) == 42)
        #expect(lookup(Node(1, [Node(nil, [Node(42)])])) == 1)
    }

    @Test
    func `a failed ownership read does not establish that the agent owns the item`() {
        #expect(owner(of: Node(1, [Node(nil, [Node(42)])])) == nil)
        #expect(owner(of: Node(1, [Node(1, nil)])) == nil)
    }

    @Test
    func `only a confirmed ownerless child with zero size can be skipped during reflow`() {
        let placed = CGRect(x: 100, y: 0, width: 24, height: 30)
        func placeholder(owner: pid_t?, frame: CGRect?, overflow: Bool = false) -> Bool {
            MenuBarAgentWindow.Entry(
                resolvedOwnerPID: owner, agentPID: 1, frame: frame, agentIdentifier: overflow ? "menu-bar-overflow-indicator" : nil
            ).isDepartingPlaceholder
        }
        #expect(placeholder(owner: 1, frame: .zero))
        #expect(!placeholder(owner: 1, frame: nil))
        #expect(!placeholder(owner: nil, frame: .zero))
        #expect(!placeholder(owner: 42, frame: .zero))
        #expect(!placeholder(owner: 1, frame: placed))
        #expect(!placeholder(owner: 1, frame: .zero, overflow: true))
    }

    @Test
    func `the chevron is pressed only while a fresh read still says it's collapsed, and a failed read is left to the retry`() {
        var presses = 0
        let press: () -> AXError = {
            presses += 1
            return .success
        }
        let collapsed = "menu-bar-overflow-indicator"
        #expect(MenuBarAgentWindow.pressCollapsedOverflowIndicator(identifierRead: .cannotComplete, identifier: nil, perform: press) == .lookupUnavailable)
        #expect(MenuBarAgentWindow.pressCollapsedOverflowIndicator(identifierRead: .success, identifier: collapsed + "-expanded", perform: press) == .notAtPoint)
        #expect(presses == 0)
        #expect(MenuBarAgentWindow.pressCollapsedOverflowIndicator(identifierRead: .success, identifier: collapsed, perform: press) == .pressed)
        #expect(presses == 1)
        #expect(MenuBarAgentWindow.pressCollapsedOverflowIndicator(identifierRead: .success, identifier: collapsed) { .cannotComplete } == .actionFailed(.cannotComplete))
    }

    @Test
    func `an expansion is called off once every caller waiting for it is cancelled, and not before`() async {
        let gate = OverflowExpansionGate()
        let (started, starting) = AsyncStream<Void>.makeStream()
        var starts = started.makeAsyncIterator()

        let (aloneGo, aloneRelease) = AsyncStream<Void>.makeStream()
        let alone = Task {
            await gate.expand(on: 1) {
                starting.yield()
                var go = aloneGo.makeAsyncIterator()
                _ = await go.next()
                return !Task.isCancelled
            }
        }
        _ = await starts.next()
        alone.cancel()
        while await gate.waiters(on: 1) > 0 {
            await Task.yield()
        }
        aloneRelease.yield()
        #expect(await alone.value == false)

        let (sharedGo, sharedRelease) = AsyncStream<Void>.makeStream()
        let first = Task {
            await gate.expand(on: 2) {
                starting.yield()
                var go = sharedGo.makeAsyncIterator()
                _ = await go.next()
                return !Task.isCancelled
            }
        }
        _ = await starts.next()
        let second = Task {
            await gate.expand(on: 2) {
                Issue.record("a second press while one is in flight")
                return false
            }
        }
        while await gate.waiters(on: 2) < 2 {
            await Task.yield()
        }
        first.cancel()
        while await gate.waiters(on: 2) > 1 {
            await Task.yield()
        }
        sharedRelease.yield()
        #expect(await second.value)
        #expect(await first.value)
    }

    private actor Events {
        var list: [String] = []
        func add(_ event: String) { list.append(event) }
    }

    @Test
    func `a caller after every waiter left gets its own press, once the cancelled one has ended`() async {
        let gate = OverflowExpansionGate()
        let events = Events()
        let (started, starting) = AsyncStream<Void>.makeStream()
        var starts = started.makeAsyncIterator()
        let (go, release) = AsyncStream<Void>.makeStream()

        let cancelled = Task {
            await gate.expand(on: 3) {
                starting.yield()
                await Task.detached {
                    var next = go.makeAsyncIterator()
                    _ = await next.next()
                }.value
                await events.add("cancelled press ended")
                return !Task.isCancelled
            }
        }
        _ = await starts.next()
        cancelled.cancel()
        while await gate.waiters(on: 3) > 0 {
            await Task.yield()
        }

        let fresh = Task {
            await gate.expand(on: 3) {
                await events.add("fresh press")
                return true
            }
        }
        while await gate.waiters(on: 3) < 1 {
            await Task.yield()
        }
        #expect(await events.list.isEmpty)
        release.yield()

        #expect(await fresh.value)
        #expect(await cancelled.value == false)
        #expect(await events.list == ["cancelled press ended", "fresh press"])
    }
}
