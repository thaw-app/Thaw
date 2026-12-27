//
//  CoverSession.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// macOS draws the same items on each display, so whatever Thaw shows or hides moves them on all of them.
@MainActor
final class CoverSession {
    private let covers: [BarCover]
    private let lead: BarCover
    /// With another set the pictures end and the bar is put back in order.
    private let displays: Set<CGDirectDisplayID>
    private var following: Task<Void, Never>?
    /// It moves beneath the cover, and the Thaw Bar must not follow.
    let anchorIcon: ThawBarAnchorIcon?
    /// Items drawn beneath count as shown and those that made room as hidden, so the live list is wrong meanwhile.
    var listed: [MenuBarSection.Name: [MenuBarItem]]
    /// By its members.
    var folders: [[String]: [MenuBarItem]] = [:]
    /// These have to be gone again before the covers go.
    var shownApps = Set<String>()
    var returningApps = Set<String>()
    /// By title. A folder's icon moves beneath the cover as well.
    private let ownIcons: [String: CGRect]
    /// A click has the covers. They show the still and take presses until it clears them.
    private(set) var isHandedOver = false
    /// Clicks beneath these covers between willOpen and didOpen.
    var openings = 0
    /// The real bar is in sight through them, for an item that was opened.
    private(set) var isClear = false
    /// Stays true: the bar is on its way.
    private(set) var isBarWanted = false
    /// Stays true, as that cover has to go.
    private(set) var isOutgrown = false
    private var frontAppLooks = FrontAppLooks(front: NSWorkspace.shared.frontmostApplication?.processIdentifier, at: .now)
    private var commandSince: ContinuousClock.Instant?
    private var barFollower = MenuBarPresence.Follower()
    /// As it was before the stills were taken, so a switch during them is seen too.
    private let look: NSAppearance.Name

    private static let restoreLimit: Duration = .seconds(8)
    private static let slideLimit: Duration = .milliseconds(1500)
    private static let iconSlideLimit: Duration = .milliseconds(800)

    private init(covers: [BarCover], lead: BarCover, anchorIcon: ThawBarAnchorIcon?, ownIcons: [String: CGRect], listed: [MenuBarSection.Name: [MenuBarItem]], look: NSAppearance.Name) {
        self.covers = covers
        self.look = look
        self.lead = lead
        self.anchorIcon = anchorIcon
        self.ownIcons = ownIcons
        self.listed = listed
        displays = Self.attachedDisplays
        follow()
        following = Task { [weak self] in
            // Often enough that a sliding bar and its cover don't come apart. A clear cover hides nothing and can lag.
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(self?.isClear == true ? 100 : 33))
                // Once closed, following the bar would put a cover back up that nobody takes down.
                guard !Task.isCancelled else { return }
                self?.follow()
            }
        }
    }

    isolated deinit {
        following?.cancel()
    }

    /// All or none: a display that can't be covered would be seen moving.
    static func make(
        leadDisplay: CGDirectDisplayID,
        items: [MenuBarItem],
        listed: [MenuBarSection.Name: [MenuBarItem]],
        isGoing: (pid_t) -> Bool,
        onPress: @escaping (BarCover, CGFloat, NSEvent) -> Void
    ) async -> CoverSession? {
        let look = NSApp.effectiveAppearance.name
        var covers = [BarCover]()
        for screen in NSScreen.screens {
            switch await BarCover.make(on: screen, items: items, isLead: screen.displayID == leadDisplay, isGoing: isGoing, onPress: onPress) {
            case let .covered(cover): covers.append(cover)
            case .notNeeded: continue
            case .unsettled: return nil
            }
        }
        guard !Task.isCancelled, let lead = covers.first(where: { $0.displayID == leadDisplay }) else { return nil }
        let icon = items.first(matching: .visibleControlItem).map { ThawBarAnchorIcon(windowID: $0.windowID, cachedBounds: $0.bounds) }
        let own = Dictionary(items.filter(\.tag.isThawOwnedNamespace).map { ($0.tag.title, $0.bounds) }, uniquingKeysWith: { first, _ in first })
        return CoverSession(covers: covers, lead: lead, anchorIcon: icon, ownIcons: own, listed: listed, look: look)
    }

    private static var attachedDisplays: Set<CGDirectDisplayID> {
        Set(NSScreen.screens.map(\.displayID))
    }

    /// The display whose bar Thaw arranges and photographs.
    var displayID: CGDirectDisplayID {
        lead.displayID
    }

    var free: CGFloat {
        lead.free
    }

    /// Stands in for the item list, which lacks most of a hidden bar's items.
    var known: [MenuBarItem] {
        listed.values.flatMap(\.self) + folders.values.flatMap(\.self)
    }

    func bounds(ofOwnItem title: String) -> CGRect? {
        ownIcons[title]
    }

    /// Nil when it shows none there.
    func itemFrames(on displayID: CGDirectDisplayID) -> [CGRect]? {
        standing.first { $0.displayID == displayID && !$0.isUnseen }?.layout.itemFrames
    }

    /// Not a folder's icon or a spacer of Thaw's.
    func isThawIcon(_ seat: CoveredBarLayout.Seat, on cover: BarCover) -> Bool {
        guard seat.ownerPID == ProcessInfo.processInfo.processIdentifier else { return false }
        guard let icon = anchorIcon?.cachedBounds else { return true }
        return isSeat(seat, on: cover, of: icon)
    }

    func folder(at seat: CoveredBarLayout.Seat, on cover: BarCover) -> UUID? {
        guard seat.ownerPID == ProcessInfo.processInfo.processIdentifier else { return nil }
        let title = ownIcons.first { $0.key.hasPrefix(GroupFolders.autosavePrefix) && isSeat(seat, on: cover, of: $0.value) }?.key
        return title.flatMap { UUID(uuidString: String($0.dropFirst(GroupFolders.autosavePrefix.count))) }
    }

    /// Every bar is laid out from the right, so an item is as far from that edge on each display.
    private func isSeat(_ seat: CoveredBarLayout.Seat, on cover: BarCover, of icon: CGRect) -> Bool {
        abs((CGDisplayBounds(cover.displayID).maxX - seat.frame.midX) - (CGDisplayBounds(lead.displayID).maxX - icon.midX)) < 4
    }

    var hasSameDisplays: Bool {
        displays == Self.attachedDisplays
    }

    /// A display that goes away takes only its own cover along: on the others the items have yet to return.
    private var standing: [BarCover] {
        covers.filter(\.isInPlace)
    }

    var stands: Bool {
        !standing.isEmpty
    }

    var summary: String {
        covers.map { "display \($0.displayID) at \($0.layout.region)\($0.isUnseen ? ", hidden" : "")" }.joined(separator: ", ")
    }

    private func follow() {
        let bars = barFollower.bars()
        let homes = Set(covers.compactMap(\.barWindow))
        let pointer = BarPointer.location
        for cover in covers where !cover.isInPlace && !cover.isClosed { cover.close() }
        let covers = standing
        for cover in covers {
            cover.follow(bars, others: homes.subtracting([cover.barWindow].compactMap(\.self)))
            if BarWish.forShowing(wasUnseen: cover.isUnseen, isGone: cover.isBarGone, hasLateCover: cover.hasLateCover, isPointerNearFullScreenEdge: BarPointer.isNearFullScreenEdge(of: cover.displayID)) {
                isBarWanted = true
            }
        }
        if frontAppLooks.isDue(front: NSWorkspace.shared.frontmostApplication?.processIdentifier, at: .now), covers.contains(where: { $0.hidesMenus(items: known) }) {
            isOutgrown = true
        }
        // The stills show the bar as it looked in the other appearance.
        if NSApp.effectiveAppearance.name != look { isOutgrown = true }
        commandSince = NSEvent.modifierFlags.contains(.command) ? commandSince ?? .now : nil
        if BarWish.forDrag(isOnItem: covers.contains { $0.showsItem(at: pointer) }, commandHeldFor: commandSince?.duration(to: .now)) { isBarWanted = true }
    }

    func close() {
        following?.cancel()
        for cover in covers { cover.close() }
    }

    /// A click has the covers, which go on taking presses until it is about to press.
    func claim() {
        isHandedOver = true
    }

    /// The covers wait, to put the bar back in order behind them. A click Thaw posts reaches the item beneath.
    func lift() {
        isHandedOver = true
        isClear = true
        for cover in covers { cover.letPressesThrough(true, isClear: true) }
    }

    func takeBack() {
        isHandedOver = false
        isClear = false
        // The stills are about to show again, and have to be where the bars are now.
        if following?.isCancelled == false { follow() }
        for cover in covers { cover.letPressesThrough(false) }
    }

    func refreshLiveSeats() async {
        for cover in standing where !Task.isCancelled { await cover.refreshLiveSeats() }
    }

    /// On the display Thaw arranges, where items are opened.
    func waitForClicked(_ owners: Set<pid_t>, othersReturn: Bool, leaving: Set<String> = [], for limit: Duration, while isValid: () -> Bool = { true }) async -> [CGRect] {
        await lead.waitForClicked(owners, othersReturn: othersReturn, leaving: leaving, shown: shownApps, until: .now + limit, while: isValid)
    }

    /// True when all items are back, false when the bar only stood still without some.
    /// `isForClick` looks more often and leaves the still alone, since someone waits for a menu.
    func waitForItems(for limit: Duration? = nil, isForClick: Bool = false, besides clicked: Set<pid_t> = [], while isValid: () -> Bool) async -> Bool {
        let deadline = SuspendingClock.now + (limit ?? Self.restoreLimit)
        var progress = [CGDirectDisplayID: CoveredBarReturn]()
        var isWhole = [CGDirectDisplayID: Bool]()
        while deadline > .now, isValid() {
            try? await Task.sleep(for: .milliseconds(isForClick ? 40 : 150))
            guard !Task.isCancelled else { return false }
            for cover in standing where isWhole[cover.displayID] == nil {
                let reading = await cover.reading(shown: shownApps, away: returningApps, besides: clicked)
                if progress[cover.displayID, default: CoveredBarReturn()].isOver(reading, at: .now) { isWhole[cover.displayID] = reading?.standing == .whole }
            }
            let covers = standing
            if covers.allSatisfy({ isWhole[$0.displayID] != nil }) { return !covers.isEmpty && covers.allSatisfy { isWhole[$0.displayID] == true } }
            if !isForClick { await refreshLiveSeats() }
        }
        return false
    }

    func waitForSlide(while isValid: () -> Bool) async {
        let deadline = SuspendingClock.now + Self.slideLimit
        for cover in standing { await cover.waitForSlide(until: deadline, while: { isValid() && cover.isInPlace }) }
    }

    /// An icon that is never still takes all of the time, so there is less of it.
    func waitForSlide(of owners: Set<pid_t>, while isValid: () -> Bool = { true }) async {
        await lead.waitForSlide(of: owners, until: .now + Self.iconSlideLimit, while: isValid)
    }
}
