//
//  BarCover.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXCore
import ThawAXProvider
import ThawCapture

/// A hidden bar has no still: macOS goes on drawing its items out of sight, where they can move freely.
@MainActor
final class BarCover {
    enum Attempt {
        case covered(BarCover)
        /// Nothing on this bar would move, or it is not on screen.
        case notNeeded
        case unsettled
    }

    let displayID: CGDirectDisplayID
    let layout: CoveredBarLayout
    let free: CGFloat
    private let panel: CoveredBarPanel?
    /// For another desktop the user switches to before the bar is back.
    private let stand: CoveredBarPanel?
    /// The items of a bar out of sight, for the cover it needs if it shows after all.
    private let hiddenItems: CGImage?
    private var late: CoveredBarPanel?
    private var isCoveringLate = false
    private var lateFailures = 0
    /// The first tries fail while the bar has only begun to slide in.
    private static let lateLimit = 12
    private let screen: NSScreen
    private let onPress: (CGFloat, NSEvent) -> Void
    let barWindow: CGWindowID?

    private init(displayID: CGDirectDisplayID, layout: CoveredBarLayout, free: CGFloat, panel: CoveredBarPanel?, stand: CoveredBarPanel?, barWindow: CGWindowID?, hiddenItems: CGImage?, screen: NSScreen, onPress: @escaping (CGFloat, NSEvent) -> Void) {
        self.displayID = displayID
        self.layout = layout
        self.free = free
        self.panel = panel
        self.stand = stand
        self.barWindow = barWindow
        display = CGDisplayBounds(displayID)
        self.hiddenItems = hiddenItems
        self.screen = screen
        self.onPress = onPress
    }

    isolated deinit {
        close()
    }

    /// Does not show the cover, so all displays are covered at once. `isLead` is the display whose bar Thaw arranges.
    /// macOS can draw a hidden app for a moment more, and on the still it would be an icon that is not there.
    static func make(on screen: NSScreen, items: [MenuBarItem], isLead: Bool, isGoing: (pid_t) -> Bool, onPress: @escaping (BarCover, CGFloat, NSEvent) -> Void) async -> Attempt {
        let displayID = screen.displayID
        let bounds = CGDisplayBounds(displayID)
        let shown = MenuBarPresence.barFrame(on: displayID)
        guard shown == nil || abs((shown?.minY ?? 0) - bounds.minY) < 0.5 else { return .unsettled }
        // A display without a bar of its own has nothing to read.
        guard let before = await drawnBar(on: displayID) else { return isLead || shown != nil ? .unsettled : .notNeeded }
        guard !before.contains(where: { $0.frame.width > 4 && isGoing($0.ownerPID) }) else { return .unsettled }
        let height = screen.getMenuBarHeight() ?? screen.getMenuBarHeightEstimate()
        let bar = shown ?? CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: height)
        guard let edge = OverflowSlackCheck.laneLeadingEdge(MenuBarCapacitySnapshot.capture(on: screen, items: items)),
              let layout = CoveredBarLayout(entries: before, laneLeadingEdge: edge, bar: bar, allowsArrow: !isLead, isMovable: isMovable)
        else { return isLead ? .unsettled : .notNeeded }
        let free = OverflowSlackCheck.freeRoom(drawn: before.map(\.frame), laneLeadingEdge: edge) ?? 0
        weak var made: BarCover?
        let press: (CGFloat, NSEvent) -> Void = { x, event in
            if let made { onPress(made, x, event) }
        }
        guard shown != nil else {
            let items = await itemsOutOfSight(in: layout.region, on: displayID)
            guard !Task.isCancelled else { return .unsettled }
            let cover = BarCover(displayID: displayID, layout: layout, free: free, panel: nil, stand: nil, barWindow: nil, hiddenItems: items, screen: screen, onPress: press)
            made = cover
            return .covered(cover)
        }
        guard let still = await BarStill.take(of: layout.region, on: displayID, excluding: ThawBarPanel.windowsInMenuBar, within: BarStill.firstLimit),
              // A bar that changed during the still would jump when the cover goes up.
              let after = await drawnBar(on: displayID), after == before, !Task.isCancelled
        else { return .unsettled }
        guard let cover = shownCover(still, displayID: displayID, layout: layout, free: free, screen: screen, onPress: press) else { return .unsettled }
        made = cover
        return .covered(cover)
    }

    private static func shownCover(
        _ still: CGImage,
        displayID: CGDirectDisplayID,
        layout: CoveredBarLayout,
        free: CGFloat,
        screen: NSScreen,
        onPress: @escaping (CGFloat, NSEvent) -> Void
    ) -> BarCover? {
        let bounds = CGDisplayBounds(displayID)
        guard let window = MenuBarPresence.bars().first(where: { abs($0.frame.minX - bounds.minX) < 1 && abs($0.frame.width - bounds.width) < 1 }) else { return nil }
        let panel = { followsBars in
            CoveredBarPanel(still: still, region: layout.region, on: screen, followsBars: followsBars, onPress: onPress)
        }
        // A full-screen Space takes no ordinary window, only one that joins every Space.
        let isFullscreen = window.isFullscreen
        let cover = BarCover(
            displayID: displayID,
            layout: layout,
            free: free,
            panel: isFullscreen ? nil : panel(false),
            stand: isFullscreen ? nil : panel(true),
            barWindow: isFullscreen ? nil : window.windowID,
            hiddenItems: nil,
            screen: screen,
            onPress: onPress
        )
        if isFullscreen { cover.late = panel(true) }
        cover.isUnseen = false
        return cover
    }

    func follow(_ bars: [MenuBarPresence.Bar], others: Set<CGWindowID>) {
        let display = CGDisplayBounds(displayID)
        guard let panel, let stand else {
            let bar = MenuBarPresence.frame(of: display, among: bars)
            if bar != nil, late == nil { coverLate() }
            isBarGone = bar == nil
            late?.follow(bar.map { CGVector(dx: 0, dy: display.minY - $0.minY) })
            return
        }
        let own = bars.first { $0.windowID == barWindow }?.frame
        // Sideways macOS moves the cover along with its Space. Up and down only the bar moves.
        panel.follow(own.map { CGVector(dx: 0, dy: display.minY - $0.minY) })
        let incoming = barWindow.flatMap { MenuBarPresence.incoming(on: display, home: $0, others: others, among: bars) }
        stand.follow(incoming.map { CGVector(dx: $0.minX - display.minX, dy: display.minY - $0.minY) })
        isBarGone = own == nil && incoming == nil
    }

    /// The bar can show before its items are back, as when the pointer jumps to the edge.
    private func coverLate() {
        guard let hiddenItems, !isCoveringLate, !isClosed, !letsPressesThrough else { return }
        isCoveringLate = true
        Task {
            let still = await backgroundNow().flatMap { Self.laid(hiddenItems, on: $0) }
            // A click that took the bar meanwhile says nothing about whether it can be covered.
            guard !isClosed, !letsPressesThrough else { return isCoveringLate = false }
            guard let still else {
                lateFailures += 1
                return isCoveringLate = false
            }
            late = CoveredBarPanel(still: still, region: layout.region, on: screen, followsBars: true, onPress: onPress)
            late?.follow(MenuBarPresence.barFrame(on: displayID).map { CGVector(dx: 0, dy: CGDisplayBounds(displayID).minY - $0.minY) })
        }
    }

    private func backgroundNow() async -> CGImage? {
        let display = CGDisplayBounds(displayID)
        guard let bar = MenuBarPresence.barFrame(on: displayID) else { return nil }
        let place = layout.region.offsetBy(dx: 0, dy: bar.minY - display.minY).intersection(display).integral
        // A sliver of a bar says too little about its background.
        guard place.height >= 4, let before = await Self.drawnBar(on: displayID), let picture = await BarStill.take(of: place, on: displayID, excluding: ThawBarPanel.windowsInMenuBar),
              let after = await Self.drawnBar(on: displayID), let pixels = BarBackground.Pixels(picture)
        else { return nil }
        let scale = CGFloat(picture.width) / place.width
        let items = (before + after).filter { $0.frame.width > 4 }.map { entry in
            // Glyphs and pills reach a little past their frames.
            Int(((entry.frame.minX - place.minX - 3) * scale).rounded(.down)) ..< Int(((entry.frame.maxX - place.minX + 3) * scale).rounded(.up))
        }
        return BarBackground.cleared(pixels, of: items).map { BarBackground.extended($0, above: Int(((layout.region.height - place.height) * scale).rounded())) }?.image
    }

    private static func laid(_ items: CGImage, on behind: CGImage) -> CGImage? {
        let size = CGSize(width: items.width, height: items.height)
        guard let context = CGContext(
            data: nil,
            width: items.width,
            height: items.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(behind, in: CGRect(origin: .zero, size: size))
        context.draw(items, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }

    private static func itemsOutOfSight(in region: CGRect, on displayID: CGDirectDisplayID) async -> CGImage? {
        guard let bar = await ScreenCapture.captureMenuBarHostingWindowAsync(displayID: displayID) else { return nil }
        let place = region.offsetBy(dx: -bar.windowFrame.minX, dy: -bar.windowFrame.minY)
        return bar.image.cropping(to: CGRect(x: place.minX * bar.scale, y: place.minY * bar.scale, width: place.width * bar.scale, height: place.height * bar.scale).integral)
    }

    /// Its items are drawn all the same.
    private(set) var isBarGone = false

    private(set) var isUnseen = true

    var hasLateCover: Bool {
        late != nil || (hiddenItems != nil && lateFailures < Self.lateLimit)
    }

    /// A display that went away has no bounds.
    var isInPlace: Bool {
        CGDisplayBounds(displayID) == display
    }

    func close() {
        isClosed = true
        panel?.close()
        stand?.close()
        late?.close()
    }

    private(set) var isClosed = false
    private let display: CGRect
    /// A cover made after a click was handed on would catch it.
    private var letsPressesThrough = false

    var isBarOnScreen: Bool {
        MenuBarPresence.barFrame(on: displayID) != nil
    }

    func letPressesThrough(_ through: Bool, isClear: Bool = false) {
        letsPressesThrough = through
        for panel in [panel, stand, late].compactMap(\.self) {
            panel.ignoresMouseEvents = through
            panel.alphaValue = isClear ? 0 : 1
        }
    }

    private static func isMovable(_ pid: pid_t) -> Bool {
        if pid == ProcessInfo.processInfo.processIdentifier { return true }
        guard let app = NSRunningApplication(processIdentifier: pid)?.itemOwnerName else { return false }
        return FoldedAbsentees.isMovable(namespace: app)
    }

    private static func isRunning(_ pid: pid_t) -> Bool {
        NSRunningApplication(processIdentifier: pid) != nil
    }

    private static func drawnBar(on displayID: CGDirectDisplayID) async -> [MenuBarAgentWindow.Entry]? {
        await LiveMenuBarCaptureReader().drawnBarOnDisplay(CGDisplayBounds(displayID))
    }

    // MARK: The live parts

    func refreshLiveSeats() async {
        guard let panel = panel ?? late, isBarOnScreen, let first = await liveSeatPictures() else { return }
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled, let second = await liveSeatPictures(), !Task.isCancelled else { return }
        // Accessibility gives an item its new place while macOS still slides it there, so two looks have to agree.
        for (seat, picture) in second where first.contains(where: { $0.seat == seat && PictureComparison.isSame($0.picture, picture) }) {
            let matched = matched(picture, at: seat, in: panel.still)
            panel.show(matched, at: seat)
            stand?.show(matched, at: seat)
        }
    }

    private func matched(_ picture: CGImage, at seat: CGRect, in still: CGImage) -> CGImage {
        let scale = CGFloat(still.width) / layout.region.width
        let place = CGRect(x: ((seat.minX - layout.region.minX) * scale).rounded(), y: 0, width: CGFloat(picture.width), height: CGFloat(still.height))
        guard let before = still.cropping(to: place).flatMap(BarBackground.Pixels.init), let live = BarBackground.Pixels(picture) else { return picture }
        return BarBackground.matched(live, to: before).image ?? picture
    }

    private func liveSeatPictures() async -> [(seat: CGRect, picture: CGImage)]? {
        guard let entries = await Self.drawnBar(on: displayID), let beneath = await pictureBeneath() else { return nil }
        let region = layout.region
        let scale = CGFloat(beneath.width) / region.width
        let own = ProcessInfo.processInfo.processIdentifier
        return layout.liveSeats(among: entries, isLive: { $0 == own || !Self.isMovable($0) }).compactMap { seat, now in
            guard now.minX >= region.minX, now.maxX <= region.maxX else { return nil }
            let crop = CGRect(x: (now.minX - region.minX) * scale, y: 0, width: now.width * scale, height: CGFloat(beneath.height))
            return beneath.cropping(to: crop).map { (seat, $0) }
        }
    }

    /// The Thaw icon works while covered.
    func showsItem(at point: CGPoint) -> Bool {
        guard !isUnseen, layout.region.insetBy(dx: 0, dy: -2).contains(point), let seat = layout.seat(atX: point.x) else { return false }
        return seat.ownerPID != ProcessInfo.processInfo.processIdentifier
    }

    private func pictureBeneath() async -> CGImage? {
        await BarStill.take(of: layout.region, on: displayID, excluding: ThawBarPanel.windowsInMenuBar.union([panel, stand, late].compactMap { $0.map { CGWindowID($0.windowNumber) } }))
    }
}

// MARK: - Waiting for the bar

extension BarCover {
    /// Empty when they never stood still. `othersReturn` says that the items which made room are on their way back, `leaving` names apps that make room.
    func waitForClicked(_ owners: Set<pid_t>, othersReturn: Bool, leaving: Set<String>, shown: Set<String>, until deadline: SuspendingClock.Instant, while isValid: () -> Bool) async -> [CGRect] {
        let owners = Self.clickable(owners)
        guard !owners.isEmpty else { return [] }
        let app = { (pid: pid_t) in NSRunningApplication(processIdentifier: pid)?.itemOwnerName }
        let isLeaving = { (pid: pid_t) in app(pid).map(shown.contains) ?? false }
        // An app the cover showed that also has an item on the still never leaves the bar.
        let seated = Set(layout.seats.map(\.ownerPID))
        let makesRoom = { (pid: pid_t) in app(pid).map(leaving.contains) ?? false || (!seated.contains(pid) && isLeaving(pid)) }
        var last = [CGRect]()
        while deadline > .now, isValid(), !Task.isCancelled {
            let entries = await Self.drawnBar(on: displayID) ?? []
            let isSettled = othersReturn
                ? layout.isSettled(around: owners, among: entries, isMovable: Self.isMovable, isRunning: Self.isRunning, isLeaving: isLeaving)
                : leaving.isEmpty || layout.isUndisturbed(owners, among: entries, isLeaving: makesRoom)
            let now = isSettled ? entries.filter { owners.contains($0.ownerPID) && $0.frame.width > 4 }.map(\.frame).sorted { $0.minX < $1.minX } : []
            if !now.isEmpty, now == last { return now }
            last = now
            try? await Task.sleep(for: .milliseconds(40))
        }
        return []
    }

    /// An app drawn beneath the cover all along is off its place until the others are back, and a click would meet another item.
    func waitForItem(of seat: CoveredBarLayout.Seat, wasAway: Bool, until deadline: SuspendingClock.Instant) async -> CGRect? {
        var last: CGRect?
        var latest: CGRect?
        while deadline > .now, !Task.isCancelled {
            let now = await Self.drawnBar(on: displayID)?.filter { $0.ownerPID == seat.ownerPID && $0.frame.width > 4 }.map(\.frame)
                .min { abs($0.midX - seat.frame.midX) < abs($1.midX - seat.frame.midX) }
            if let now, now == last, wasAway || seat.isBack(at: now) { return now }
            last = now
            latest = now ?? latest
            try? await Task.sleep(for: .milliseconds(40))
        }
        return wasAway || Task.isCancelled ? nil : latest
    }

    /// Accessibility has the items in place while macOS still slides them there, so the pixels decide.
    func waitForSlide(until deadline: SuspendingClock.Instant, while isValid: () -> Bool) async {
        await waitUntilSame(looks: 2, until: deadline, while: isValid, take: { await self.pictureBeneath() })
    }

    /// Only `owners`: whatever else still moves does not matter to a click.
    func waitForSlide(of owners: Set<pid_t>, until deadline: SuspendingClock.Instant, while isValid: () -> Bool) async {
        let owners = Self.clickable(owners)
        let frames = await (Self.drawnBar(on: displayID) ?? []).filter { owners.contains($0.ownerPID) && $0.frame.width > 4 }.map(\.frame)
        guard let first = frames.first else { return }
        let place = frames.dropFirst().reduce(first) { $0.union($1) }.intersection(layout.region)
        guard !place.isEmpty else { return }
        let picture = { () async -> CGImage? in
            guard let bar = await self.pictureBeneath() else { return nil }
            let scale = CGFloat(bar.width) / self.layout.region.width
            return bar.cropping(to: CGRect(x: (place.minX - self.layout.region.minX) * scale, y: 0, width: place.width * scale, height: CGFloat(bar.height)).integral)
        }
        await waitUntilSame(looks: 1, until: deadline, while: isValid, take: picture)
    }

    /// Thaw's own extras count. What MenuBarAgent draws is everyone's.
    private static func clickable(_ owners: Set<pid_t>) -> Set<pid_t> {
        owners.filter { NSRunningApplication(processIdentifier: $0)?.itemOwnerName?.hasPrefix("com.apple.") == false }
    }

    private func waitUntilSame(looks: Int, until deadline: SuspendingClock.Instant, while isValid: () -> Bool, take: () async -> CGImage?) async {
        var last: CGImage?
        var still = 0
        while deadline > .now, still < looks, isValid(), isBarOnScreen, !Task.isCancelled {
            let picture = await take()
            still = if let picture, let last, PictureComparison.isSame(picture, last) { still + 1 } else { 0 }
            last = picture
            if still < looks { try? await Task.sleep(for: .milliseconds(80)) }
        }
    }
}

extension BarCover {
    /// Nil when the bar can't be read. Apps in `clicked` don't count: one was shown beside the others for a click.
    func reading(shown: Set<String>, away: Set<String>, besides clicked: Set<pid_t>) async -> CoveredBarLayout.Reading? {
        guard let entries = await Self.drawnBar(on: displayID) else { return nil }
        let app = { (pid: pid_t) in NSRunningApplication(processIdentifier: pid)?.itemOwnerName }
        return layout.reading(
            of: entries,
            isMovable: { !clicked.contains($0) && Self.isMovable($0) },
            isRunning: Self.isRunning,
            wasShown: { app($0).map(shown.contains) ?? false },
            wasAway: { app($0).map(away.contains) ?? false }
        )
    }
}
