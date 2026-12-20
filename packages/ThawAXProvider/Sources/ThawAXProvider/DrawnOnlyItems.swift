//
//  DrawnOnlyItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel
import ThawAXCore

public extension MenuBarItemAXProvider {
    struct RawItem: Equatable, Sendable {
        public let namespace: MenuBarItemTag.Namespace
        public let identityTitle: String
        public let displayTitle: String
        public let bounds: CGRect
        public let ownerPID: pid_t
        public let isFoldedBehindNativeOverflow: Bool

        public init(
            namespace: MenuBarItemTag.Namespace,
            identityTitle: String,
            displayTitle: String,
            bounds: CGRect,
            ownerPID: pid_t,
            isFoldedBehindNativeOverflow: Bool = false
        ) {
            self.namespace = namespace
            self.identityTitle = identityTitle
            self.displayTitle = displayTitle
            self.bounds = bounds
            self.ownerPID = ownerPID
            self.isFoldedBehindNativeOverflow = isFoldedBehindNativeOverflow
        }
    }
}

/// Status items that MenuBarAgent's window lists but whose app's own tree does not.
///
/// Some apps answer the walk at once with no extras-bar items while MenuBarAgent draws their icon.
/// Only an app with exactly one drawn entry gets an item, recorded as its extras-bar child would be.
public nonisolated enum DrawnOnlyItems {
    public typealias Entry = MenuBarAgentWindow.Entry
    public typealias RawItem = MenuBarItemAXProvider.RawItem

    /// What the selection needs to know about a running app.
    public struct App: Equatable, Sendable {
        public let bundleID: String?
        public let localizedName: String?
    }

    /// The vertical band this pass's items sit in.
    public struct Band: Equatable, Sendable {
        public let minY: CGFloat
        public let height: CGFloat
    }

    /// The owners a pass found drawn and silent.
    public struct Selection: Equatable, Sendable {
        /// Owners with one drawn entry, by pid.
        public let owners: [pid_t: Entry]
        /// Owners left out because they have more than one drawn entry.
        public let multiEntryOwners: Set<pid_t>
        /// Selected owners whose drawn entry is parked behind macOS's native overflow indicator.
        public let foldedBehindOverflow: Set<pid_t>

        public init(owners: [pid_t: Entry], multiEntryOwners: Set<pid_t>, foldedBehindOverflow: Set<pid_t> = []) {
            self.owners = owners; self.multiEntryOwners = multiEntryOwners; self.foldedBehindOverflow = foldedBehindOverflow
        }
    }

    /// How a pass records an owner whose empty answer waited on the drawn read.
    public enum Answer: Equatable, Sendable {
        case record([RawItem])
        /// The drawn read was taken mid-change, so the owner's last answer stands and the pass is incomplete.
        case keepPrior
    }

    /// What one pass knows besides the drawn read.
    public struct Pass: Sendable {
        public let apps: [pid_t: App]
        /// This app's pid, MenuBarAgent's and the control pids.
        public let excluded: Set<pid_t>
        /// The items the AX walk read this pass.
        public let axItems: [RawItem]
        /// The tallest frame that still counts as a status item.
        public let ceiling: CGFloat
        /// By bundle ID, from savedIdentityTitles(in:).
        public var savedTitles: [String: String] = [:]
        /// The CG frames of the displays, to find the bar an entry sits on. Empty measures from y = 0.
        public var screens: [CGRect] = []
    }

    /// The result of settling a pass's waiting owners.
    public struct Resolution: Equatable, Sendable {
        public let answers: [pid_t: Answer]
        public let newlyConfirmed: Set<pid_t>
        public let newlySkipped: Set<pid_t>
    }

    /// More than this share of an entry's width covered by an AX item means the item is already read.
    public static let overlapThreshold: CGFloat = 0.5

    /// The drawn entries whose owner answered this pass with no items and could own a status item.
    ///
    /// An owner qualifies when it answered empty this pass (not skipped, timed out or cooling down),
    /// is not excluded, is a running app with a bundle id outside this app's and MenuBarAgent's
    /// namespaces, and its entry is not mostly covered by an AX item read this pass.
    /// Entries folded behind macOS's native overflow control share the overflow stack's coordinates
    /// with neighbouring AX items, so overlap with another app's AX item does not mean they were read.
    public static func silentDrawnOwners(
        entries: [Entry],
        answeredEmpty: Set<pid_t>,
        excluded: Set<pid_t>,
        apps: [pid_t: App],
        axItems: [RawItem]
    ) -> Selection {
        let overflowFrames = MenuBarAgentWindow.overflowIndicatorFrames(in: entries)
        let observedOwners = Set(axItems.map(\.ownerPID))
        let grouped = Dictionary(grouping: entries.filter { entry in
            answeredEmpty.contains(entry.ownerPID) && !observedOwners.contains(entry.ownerPID)
                && !excluded.contains(entry.ownerPID) && apps[entry.ownerPID].map(ownsStatusItems) == true
        }, by: \.ownerPID)
        var owners: [pid_t: Entry] = [:]
        var multiEntryOwners = Set<pid_t>()
        var foldedBehindOverflow = Set<pid_t>()
        for (owner, ownerEntries) in grouped {
            guard ownerEntries.count == 1, let entry = ownerEntries.first else {
                multiEntryOwners.insert(owner)
                continue
            }
            let isFolded = MenuBarItemGeometry.isFoldedBehindNativeOverflow(entry.frame, overflowBounds: overflowFrames, minimumCoverage: overlapThreshold)
            if isFolded || !axItems.contains(where: { covers($0.bounds, entry.frame) }) {
                owners[owner] = entry
                if isFolded { foldedBehindOverflow.insert(owner) }
            }
        }
        return Selection(owners: owners, multiEntryOwners: multiEntryOwners, foldedBehindOverflow: foldedBehindOverflow)
    }

    private static func ownsStatusItems(_ app: App) -> Bool {
        guard let bundleID = app.bundleID else { return false }
        let namespace = MenuBarItemAXProvider.namespace(forBundleIdentifier: bundleID, localizedName: app.localizedName)
        return namespace != .thaw && namespace != .menuBarAgent
    }

    /// Whether an item covers more than the threshold of an entry's width on the same row.
    public static func covers(_ item: CGRect, _ entry: CGRect) -> Bool {
        guard entry.width > 0, item.minY < entry.maxY, entry.minY < item.maxY else { return false }
        let shared = min(item.maxX, entry.maxX) - max(item.minX, entry.minX)
        return shared > entry.width * overlapThreshold
    }

    /// The item an extras-bar child of the app would give, with the saved identity when there is one.
    public static func rawItem(
        ownerPID: pid_t,
        app: App,
        frame: CGRect,
        savedTitle: String? = nil,
        isFoldedBehindNativeOverflow: Bool = false
    ) -> RawItem? {
        let namespace = MenuBarItemAXProvider.namespace(forBundleIdentifier: app.bundleID, localizedName: app.localizedName)
        guard let item = MenuBarItemAXProvider.rawItem(
            namespace: namespace,
            labels: AXItemLabels(),
            fallbackIndex: 0,
            bounds: frame,
            ownerPID: ownerPID
        ).item else { return nil }
        return RawItem(
            namespace: item.namespace,
            identityTitle: savedTitle ?? item.identityTitle,
            displayTitle: app.localizedName ?? savedTitle ?? item.displayTitle,
            bounds: frame,
            ownerPID: ownerPID,
            isFoldedBehindNativeOverflow: isFoldedBehindNativeOverflow
        )
    }

    /// The median band of this pass's items seated on the entry's bar. MenuBarAgent's own items are
    /// left out, since its wrappers span the full bar height, and so are items parked off the bar or
    /// on another display, which would move the entry there. With none, the entry keeps its frame.
    public static func band(of axItems: [RawItem], around entry: CGRect, screens: [CGRect]) -> Band? {
        func bar(holding frame: CGRect) -> CGRect? {
            guard !screens.isEmpty else { return frame.midY <= MenuBarItem.maxBarBandMidY ? .zero : nil }
            return MenuBarItemGeometry.barScreen(holding: frame, among: screens)
        }
        guard let entryBar = bar(holding: entry) else { return nil }
        let frames = axItems.filter { $0.namespace != .menuBarAgent && bar(holding: $0.bounds) == entryBar }.map(\.bounds)
        guard !frames.isEmpty else { return nil }
        return Band(minY: median(frames.map(\.minY)), height: median(frames.map(\.height)))
    }

    private static func median(_ values: [CGFloat]) -> CGFloat {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }

    /// The entry's frame as an AX item would report it.
    ///
    /// The drawn entry spans the full bar height, so the band of this pass's items gives the
    /// vertical extent. With no band, an entry taller than the ceiling is inset to it, centred.
    public static func normalizedFrame(entry: CGRect, band: Band?, ceiling: CGFloat) -> CGRect {
        if let band {
            return CGRect(x: entry.minX, y: band.minY, width: entry.width, height: band.height)
        }
        guard entry.height > ceiling else { return entry }
        return entry.insetBy(dx: 0, dy: (entry.height - ceiling) / 2)
    }

    /// Settles the owners whose empty answer waited on the drawn read.
    ///
    /// A settled read records the synthesized item for each confirmed owner and nothing for the rest.
    /// A nil read, taken mid-change, keeps every waiting owner's last answer and guesses nothing.
    public static func resolve(
        pending: Set<pid_t>,
        read: [Entry]?,
        pass: Pass,
        ledger: DrawnOnlyOwnerLedger,
        now: ContinuousClock.Instant = .now
    ) -> Resolution {
        guard let read else {
            let observed = Set(pass.axItems.map(\.ownerPID))
            if !observed.isEmpty {
                _ = ledger.confirm(silent: [], answered: observed, running: Set(pass.apps.keys), now: now)
            }
            let answers = pending.reduce(into: [pid_t: Answer]()) { result, owner in
                result[owner] = observed.contains(owner) ? .record([]) : .keepPrior
            }
            return Resolution(answers: answers, newlyConfirmed: [], newlySkipped: [])
        }
        let selection = silentDrawnOwners(
            entries: read, answeredEmpty: pending, excluded: pass.excluded, apps: pass.apps, axItems: pass.axItems
        )
        let confirmation = ledger.confirm(
            silent: Set(selection.owners.keys),
            answered: pending.union(pass.axItems.map(\.ownerPID)),
            running: Set(pass.apps.keys),
            immediatelyConfirmed: selection.foldedBehindOverflow,
            now: now
        )
        var answers: [pid_t: Answer] = [:]
        for owner in pending {
            guard confirmation.confirmed.contains(owner), let entry = selection.owners[owner],
                  let item = item(for: owner, entry: entry, pass: pass, isFoldedBehindNativeOverflow: selection.foldedBehindOverflow.contains(owner))
            else {
                answers[owner] = .record([])
                continue
            }
            answers[owner] = .record([item])
        }
        return Resolution(
            answers: answers,
            newlyConfirmed: confirmation.newlyConfirmed,
            newlySkipped: ledger.firstSkips(of: selection.multiEntryOwners)
        )
    }

    /// The items a walk without empty answers adds (e.g. helper walk); `immediateOnly` owners require folded geometry.
    public static func confirmedItems(
        confirmed: Set<pid_t>,
        immediateOnly: Set<pid_t> = [],
        read: [Entry],
        pass: Pass
    ) -> [RawItem] {
        let silent = confirmed.union(immediateOnly).subtracting(pass.axItems.map(\.ownerPID))
        guard !silent.isEmpty else { return [] }
        let selection = silentDrawnOwners(
            entries: read, answeredEmpty: silent, excluded: pass.excluded, apps: pass.apps, axItems: pass.axItems
        )
        let allowed = confirmed.union(immediateOnly.intersection(selection.foldedBehindOverflow))
        return selection.owners.sorted { $0.key < $1.key }.compactMap { owner, entry in
            guard allowed.contains(owner) else { return nil }
            return item(for: owner, entry: entry, pass: pass, isFoldedBehindNativeOverflow: selection.foldedBehindOverflow.contains(owner))
        }
    }

    /// The item an owner's drawn entry stands for, sized to the band this pass's items sit in.
    private static func item(for owner: pid_t, entry: Entry, pass: Pass, isFoldedBehindNativeOverflow: Bool) -> RawItem? {
        guard let app = pass.apps[owner] else { return nil }
        let band = band(of: pass.axItems, around: entry.frame, screens: pass.screens)
        let frame = normalizedFrame(entry: entry.frame, band: band, ceiling: pass.ceiling)
        return rawItem(
            ownerPID: owner,
            app: app,
            frame: frame,
            savedTitle: app.bundleID.flatMap { pass.savedTitles[$0] },
            isFoldedBehindNativeOverflow: isFoldedBehindNativeOverflow
        )
    }
}

/// The walk's drawn-only fallback: which owners wait for the drawn read, and what each is recorded as.
/// Holds the ledger and the diagnostics, so the walk only reads the bar and records the answers.
public nonisolated final class DrawnOnlyInventory: Sendable {
    private let diagLog = DiagLog(category: "MenuBarItemAXProvider")
    private let ledger = DrawnOnlyOwnerLedger()
    private let diagnostics = DrawnSilentOwnerDiagnostics()
    private let savedOrder: @Sendable () -> [String: [String]]

    /// - Parameter savedOrder: Reads the saved section order that gives drawn-only items their identity.
    public init(savedOrder: @escaping @Sendable () -> [String: [String]] = { AXProviderConfiguration.current.savedOrder() }) {
        self.savedOrder = savedOrder
    }

    /// Owners whose empty answer waits for the drawn read: those drawn, and those the ledger watches.
    public func candidates(drawn: [DrawnOnlyItems.Entry]?) -> Set<pid_t> {
        ledger.owners.union(drawn?.map(\.ownerPID) ?? [])
    }

    /// Settles the waiting owners against the drawn read, and hands the read to the diagnostics.
    ///
    /// - Parameters:
    ///   - pending: Owners that answered empty and waited for the read.
    ///   - answeredEmpty: Every owner that answered empty this pass, for the diagnostics.
    ///   - read: A settled read of MenuBarAgent's window, or nil when there was none or it was mid-change.
    ///   - apps: The running apps by pid.
    ///   - excluded: MenuBarAgent's pid and the control pids.
    ///   - axItems: The items the AX walk read this pass.
    public func answers(
        pending: Set<pid_t>,
        answeredEmpty: Set<pid_t>,
        read: [DrawnOnlyItems.Entry]?,
        apps: [pid_t: NSRunningApplication],
        excluded: Set<pid_t>,
        axItems: [DrawnOnlyItems.RawItem]
    ) -> [pid_t: DrawnOnlyItems.Answer] {
        if let read {
            diagnostics.note(drawn: read, answeredEmpty: answeredEmpty, apps: apps)
        }
        if pending.isEmpty {
            guard !ledger.owners.isEmpty else { return [:] }
            _ = ledger.confirm(silent: [], answered: Set(axItems.map(\.ownerPID)), running: Set(apps.keys))
            return [:]
        }
        let pass = pass(apps: apps, excluded: excluded, axItems: axItems)
        let resolution = DrawnOnlyItems.resolve(pending: pending, read: read, pass: pass, ledger: ledger)
        let name = { (pid: pid_t) in pass.apps[pid]?.bundleID ?? "(pid \(pid))" }
        for owner in resolution.newlyConfirmed.sorted() {
            diagLog.info("menuBarItems: \(name(owner)) is drawn but lists no items of its own; showing its icon from MenuBarAgent's window")
        }
        for owner in resolution.newlySkipped.sorted() {
            diagLog.info("menuBarItems: \(name(owner)) has more than one drawn entry but lists no items of its own; not showing it")
        }
        return resolution.answers
    }

    /// Whether any owner is confirmed drawn-only, so a walk can skip reading the bar when none is.
    public var hasConfirmedOwners: Bool {
        !ledger.confirmedOwners().isEmpty
    }

    /// The items for confirmed owners that a walk without empty answers found nothing for. See DrawnOnlyItems.confirmedItems.
    public func confirmedItems(
        read: [DrawnOnlyItems.Entry]?,
        apps: [pid_t: NSRunningApplication],
        excluded: Set<pid_t>,
        axItems: [DrawnOnlyItems.RawItem]
    ) -> [DrawnOnlyItems.RawItem] {
        let snapshot = ledger.confirmedSnapshot()
        guard !snapshot.isEmpty, let read else { return [] }
        return DrawnOnlyItems.confirmedItems(
            confirmed: snapshot.matured,
            immediateOnly: snapshot.immediateOnly,
            read: read,
            pass: pass(apps: apps, excluded: excluded, axItems: axItems)
        )
    }

    private func pass(
        apps: [pid_t: NSRunningApplication],
        excluded: Set<pid_t>,
        axItems: [DrawnOnlyItems.RawItem]
    ) -> DrawnOnlyItems.Pass {
        DrawnOnlyItems.Pass(
            apps: apps.mapValues { DrawnOnlyItems.App(bundleID: $0.bundleIdentifier, localizedName: $0.localizedName) },
            excluded: excluded.union([getpid()]),
            axItems: axItems,
            ceiling: MenuBarItemAXProvider.maxItemHeight(menuBarHeight: AXProviderConfiguration.current.menuBarHeight()),
            savedTitles: DrawnOnlyItems.savedIdentityTitles(in: savedOrder()),
            screens: BarAxis.liveDisplayBounds()
        )
    }
}
