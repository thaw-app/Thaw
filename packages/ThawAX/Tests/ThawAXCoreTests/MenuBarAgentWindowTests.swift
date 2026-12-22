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
}

struct MenuBarAgentWindowMultiSpaceTests {
    private func entry(_ pid: pid_t, x: CGFloat = 100, width: CGFloat = 24) -> MenuBarAgentWindow.Entry {
        .init(ownerPID: pid, frame: CGRect(x: x, y: 0, width: width, height: 30))
    }

    @Test
    func `skips MenuBarRevealShield and empty unknown overlays while keeping every per-Space bar window`() {
        let display = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let extended = CGRect(x: 60, y: -720, width: 1280, height: 720)
        let barFrame = CGRect(x: 0, y: 0, width: 1512, height: 33)
        let extBarFrame = CGRect(x: 60, y: -720, width: 1280, height: 30)

        let candidates: [MenuBarAgentWindow.WindowCandidate] = [
            .init(frame: barFrame, subrole: kAXUnknownSubrole, identifier: "MenuBarRevealShield", hasChildren: false),
            .init(frame: barFrame, subrole: kAXDialogSubrole, identifier: nil, hasChildren: nil),
            .init(frame: barFrame, subrole: kAXDialogSubrole, identifier: nil, hasChildren: nil),
            .init(frame: barFrame, subrole: kAXDialogSubrole, identifier: nil, hasChildren: nil),
            .init(frame: extBarFrame, subrole: kAXDialogSubrole, identifier: nil, hasChildren: nil),
        ]

        #expect(MenuBarAgentWindow.windowIndices(onDisplay: display, among: candidates) == [1, 2, 3])
        #expect(MenuBarAgentWindow.windowIndices(onDisplay: extended, among: candidates) == [4])
        #expect(MenuBarAgentWindow.windowIndices(onDisplay: nil, among: candidates) == [1, 2, 3, 4])

        // Even without its identifier, an empty AXUnknown overlay loses to real AXDialog bars and cannot stand alone.
        let namelessShield = MenuBarAgentWindow.WindowCandidate(
            frame: barFrame, subrole: kAXUnknownSubrole, identifier: nil, hasChildren: false
        )
        #expect(MenuBarAgentWindow.windowIndices(onDisplay: display, among: [namelessShield]) == [])
        #expect(MenuBarAgentWindow.windowIndices(onDisplay: display, among: [namelessShield, candidates[1]]) == [1])

        // Failed frame or subrole reads flag hadUnreadableCandidate so callers never assume unanimous agreement.
        let unreadableFrame = MenuBarAgentWindow.WindowCandidate(frame: nil)
        let unreadableSubrole = MenuBarAgentWindow.WindowCandidate(frame: barFrame, subrole: nil, hasChildren: true)
        let cleanSelection = MenuBarAgentWindow.selectWindows(onDisplay: display, among: candidates)
        #expect(cleanSelection == .init(indices: [1, 2, 3], hadUnreadableCandidate: false))
        #expect(MenuBarAgentWindow.selectWindows(onDisplay: display, among: [candidates[1], unreadableFrame]) == .init(indices: [0], hadUnreadableCandidate: true))
        #expect(MenuBarAgentWindow.selectWindows(onDisplay: display, among: [candidates[1], unreadableSubrole]) == .init(indices: [0], hadUnreadableCandidate: true))
    }

    @Test
    func `multi-window overflow expansion combines results and skips already-pressed windows on retry`() async {
        #expect(MenuBarAgentWindow.combineOverflowExpansionResults([]) == .lookupUnavailable)
        #expect(MenuBarAgentWindow.combineOverflowExpansionResults([.notAtPoint, .pressed, .lookupUnavailable]) == .pressed)
        #expect(MenuBarAgentWindow.combineOverflowExpansionResults([.notAtPoint, .lookupUnavailable]) == .lookupUnavailable)
        #expect(MenuBarAgentWindow.combineOverflowExpansionResults([.notAtPoint, .actionFailed(.cannotComplete)]) == .actionFailed(.cannotComplete))
        #expect(MenuBarAgentWindow.combineOverflowExpansionResults([.actionFailed(.cannotComplete), .lookupUnavailable]) == .actionFailed(.cannotComplete))
        #expect(MenuBarAgentWindow.combineOverflowExpansionResults([.notAtPoint, .notAtPoint]) == .notAtPoint)

        // Partial success with window reordering on retry: already-pressed "space1" is skipped on pass 2.
        var partialCalls: [String: Int] = [:]
        var partialPasses = 0
        let partialRetry = await MenuBarAgentWindow.expandCollapsedAcrossWindows(
            sleep: { true },
            windows: {
                partialPasses += 1
                return partialPasses == 1 ? ["space1", "space2"] : ["space2", "space1"]
            },
            expand: { key in
                partialCalls[key, default: 0] += 1
                if key == "space1" { return .pressed }
                return partialPasses == 1 ? .lookupUnavailable : .pressed
            }
        )
        #expect(partialPasses == 2)
        #expect(partialRetry == .pressed)
        #expect(partialCalls["space1"] == 1)
        #expect(partialCalls["space2"] == 2)
    }

    @Test
    func `multi-window overflow expansion never double-presses timed-out windows or retries resolved passes`() async {
        // Timed-out action on "space1" + unresolved "space2": "space1" is never pressed a second time,
        // and the failed action outranks non-press outcomes from the retried window.
        var failedCalls: [String: Int] = [:]
        var failedPasses = 0
        let failedRetry = await MenuBarAgentWindow.expandCollapsedAcrossWindows(
            sleep: { true },
            windows: {
                failedPasses += 1
                return ["space1", "space2"]
            },
            expand: { key in
                failedCalls[key, default: 0] += 1
                if key == "space1" { return .actionFailed(.cannotComplete) }
                return failedPasses == 1 ? .lookupUnavailable : .notAtPoint
            }
        )
        #expect(failedPasses == 2)
        #expect(failedRetry == .actionFailed(.cannotComplete))
        #expect(failedCalls["space1"] == 1)
        #expect(failedCalls["space2"] == 2)

        // When all windows resolve on pass 1 (including .actionFailed alone), no sleep or second pass occurs.
        var resolvedPasses = 0
        let noRetryNeeded = await MenuBarAgentWindow.expandCollapsedAcrossWindows(
            sleep: { true },
            windows: {
                resolvedPasses += 1
                return ["space1", "space2", "space3"]
            },
            expand: { key in
                key == "space2" ? .pressed : .notAtPoint
            }
        )
        #expect(resolvedPasses == 1)
        #expect(noRetryNeeded == .pressed)

        var standaloneFailPasses = 0
        let standaloneFail = await MenuBarAgentWindow.expandCollapsedAcrossWindows(
            sleep: { true },
            windows: {
                standaloneFailPasses += 1
                return ["space1"]
            },
            expand: { _ in .actionFailed(.cannotComplete) }
        )
        #expect(standaloneFailPasses == 1)
        #expect(standaloneFail == .actionFailed(.cannotComplete))
    }

    @Test
    func `agreed settled entries require every per-Space window to succeed, settle, and match`() {
        let barA = [entry(10, x: 920), entry(20, x: 1100)]
        let barB = [entry(10, x: 960), entry(20, x: 1100)]
        let departing = [entry(10, x: 920), MenuBarAgentWindow.Entry(ownerPID: 1, frame: .zero)]

        #expect(MenuBarAgentWindow.agreedSettledEntries(across: [barA, barA]) == .settled(barA))
        #expect(MenuBarAgentWindow.agreedSettledEntries(across: [barA, barB]) == .disagreed)
        #expect(MenuBarAgentWindow.agreedSettledEntries(across: [barA, barB, nil]) == .disagreed)
        #expect(MenuBarAgentWindow.agreedSettledEntries(across: [barA, nil, barB]) == .disagreed)
        #expect(MenuBarAgentWindow.agreedSettledEntries(across: [barA, nil]) == .unavailable)
        #expect(MenuBarAgentWindow.agreedSettledEntries(across: [barA, departing]) == .unavailable)
        #expect(MenuBarAgentWindow.agreedSettledEntries(across: [barA, []]) == .unavailable)
        #expect(MenuBarAgentWindow.agreedSettledEntries(across: []) == .unavailable)
        #expect(MenuBarAgentWindow.agreedSettledEntries(across: nil) == .unavailable)
    }
}
