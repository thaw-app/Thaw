//
//  LayoutAbsentItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// An item macOS folds drops out of the Accessibility walk, so it is drawn from the saved order instead.
/// Its window ID marks it: a drop records its new place and moves nothing.
nonisolated enum LayoutAbsentItems {
    /// Just under the cache's divider stand-ins.
    static let standInWindowID: CGWindowID = 0x7FFF_FEFF

    static func isStandIn(_ item: MenuBarItem) -> Bool {
        item.windowID == standInWindowID && item.ownerPID == 0
    }

    /// Nil when the identifier names no item.
    static func standIn(for identifier: String) -> MenuBarItem? {
        guard let tag = MenuBarItemImageCache.diskEntryTag(identifier: identifier, instanceIndex: instanceIndex(of: identifier)) else { return nil }
        return MenuBarItem(
            tag: tag,
            windowID: standInWindowID,
            ownerPID: 0,
            sourcePID: nil,
            bounds: .zero,
            title: tag.title,
            isOnScreen: false
        )
    }

    /// A clock's minutes and the number in AppKit's _NS:<number> belong to the title.
    private static func instanceIndex(of identifier: String) -> Int {
        guard let original = DoubledItems.original(of: identifier), !original.hasSuffix(":_NS"), !identifier.contains(/\d:\d{2}$/) else { return 0 }
        return Int(identifier.dropFirst(original.count + 1)) ?? 0
    }

    static func absentIdentifiers(recorded: [String], present: Set<String>, runningBundleIDs: Set<String>) -> [String] {
        // Listed whether or not the arrow is up: an item missing from Layout can't be moved at all.
        FoldedAbsentees.identifiers(
            recordedVisible: recorded,
            inventory: present,
            runningBundleIDs: runningBundleIDs,
            concealed: [],
            nativeOverflowActive: true,
            settled: true
        ).filter { identifier in
            guard let item = standIn(for: identifier) else { return false }
            return !item.tag.isTransientIndicator
                && !MenuBarItemTag.hasVolatileTitles(FoldedAbsentees.namespace(of: identifier))
        }
    }

    /// Only while the arrow is up: otherwise an absent Apple item is switched off.
    static func foldedAppleIdentifiers(
        recorded: [String],
        present: Set<String>,
        arrowUp: Bool,
        isListable: (MenuBarItem) -> Bool
    ) -> [String] {
        guard arrowUp else { return [] }
        let present = Set(present.map(MenuBarItemTag.canonicalPersistentIdentifier))
        var seen = Set<String>()
        return recorded.filter { identifier in
            let canonical = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
            let namespace = FoldedAbsentees.namespace(of: canonical)
            guard namespace.hasPrefix("com.apple."), !isTransientAppleItem(namespace: namespace), !present.contains(canonical),
                  seen.insert(canonical).inserted, let item = standIn(for: identifier), !item.tag.isTransientIndicator
            else { return false }
            return isListable(item)
        }
    }

    static func adding(
        to items: [MenuBarItem],
        in section: MenuBarSectionName,
        order: [MenuBarSectionName: [String]],
        concealed: Set<String>,
        allowsAlwaysHidden: Bool,
        present: Set<String>,
        runningBundleIDs: Set<String>,
        arrowUp: Bool = false,
        nativeHiding: Bool = false,
        isListableApple: (MenuBarItem) -> Bool = { _ in true },
        isGone: (String) -> Bool = { _ in false }
    ) -> [MenuBarItem] {
        let absent = { (recorded: [String]) in
            absentIdentifiers(recorded: recorded, present: present, runningBundleIDs: runningBundleIDs)
        }
        let isConcealed = { (identifier: String) in ItemConcealment.isConcealed(identifier, in: concealed) }
        let visible = order[.visible] ?? []
        switch section {
        case .visible:
            let apple = Set(foldedAppleIdentifiers(recorded: visible, present: present, arrowUp: arrowUp, isListable: isListableApple))
            // Under Native hiding an item overflow conceals is still listed in Visible.
            let absentees = Set(absent(visible).filter { isConcealed($0) ? nativeHiding : !isGone($0) }).union(apple)
            return inserting(visible.filter(absentees.contains), into: items, recorded: visible)
        case .hidden:
            // With Always Hidden off its items are listed in Hidden, as the cache lists them.
            let recorded = (order[.hidden] ?? []) + (allowsAlwaysHidden ? [] : order[.alwaysHidden] ?? [])
            // Under Native hiding none is listed in Hidden, which would split its group.
            let overflowed = nativeHiding ? [] : absent(visible).filter(isConcealed).compactMap(standIn(for:))
            return inserting(absent(recorded), into: items, recorded: recorded) + overflowed
        case .alwaysHidden:
            guard allowsAlwaysHidden else { return items }
            let recorded = order[.alwaysHidden] ?? []
            return inserting(absent(recorded), into: items, recorded: recorded)
        }
    }

    private static func inserting(_ absentees: [String], into items: [MenuBarItem], recorded: [String]) -> [MenuBarItem] {
        guard !absentees.isEmpty else { return items }
        var authoredByCanonical = [String: String]()
        for identifier in absentees {
            authoredByCanonical[MenuBarItemTag.canonicalPersistentIdentifier(identifier)] = identifier
        }
        let lane = FoldedAbsentees.lane(items.map(\.uniqueIdentifier), inserting: absentees, recorded: recorded)
        // The lane only inserts, so the cached items come back in their own order.
        var cached = items.makeIterator()
        return lane.compactMap { identifier in
            if let authored = authoredByCanonical.removeValue(forKey: identifier) {
                return standIn(for: authored)
            }
            return cached.next()
        }
    }
}

extension LayoutAbsentItems {
    /// Native hiding switches an app off whole, so moving a folded item without its app's drawn ones hides nothing.
    static func withAppItems(of members: [MenuBarItem], among sourceItems: [MenuBarItem], nativeHiding: Bool) -> [MenuBarItem] {
        let apps = Set(members.filter(isStandIn).map(\.tag.namespace))
        guard nativeHiding, !apps.isEmpty else { return members }
        let moved = Set(members.map(\.uniqueIdentifier))
        let listed = sourceItems.filter { moved.contains($0.uniqueIdentifier) || apps.contains($0.tag.namespace) }
        let listedIDs = Set(listed.map(\.uniqueIdentifier))
        return listed + members.filter { !listedIDs.contains($0.uniqueIdentifier) }
    }

    /// Items that came along with their app count, and so does a member of the handle that is gone, which leaves the group incomplete.
    static func expectedCount(of handleIdentifiers: [String], moving members: [MenuBarItem]) -> Int {
        Set(handleIdentifiers).union(members.map(\.uniqueIdentifier)).count
    }

    /// A folded item is in no cache, so a move that looks it up by tag would find nothing to move.
    static func listed(_ tag: MenuBarItemTag, cached: MenuBarItem?, layout: [MenuBarItem]) -> MenuBarItem? {
        cached ?? layout.first { isStandIn($0) && $0.tag == tag }
    }

    @MainActor
    static func listedItem(withTag tag: MenuBarItemTag, appState: AppState) -> MenuBarItem? {
        let cached = appState.itemManager.managedItem(withTag: tag)
        let layout = cached == nil ? MenuBarSection.Name.allCases.flatMap { MenuBarSearchItemActions.layoutItems(in: $0, appState: appState) } : []
        return listed(tag, cached: cached, layout: layout)
    }

    /// A stand-in owns no window, so Accessibility moves can neither place it nor anchor on it.
    static func blockTouchesStandIn(_ reordered: [MenuBarItem], block: Range<Int>) -> Bool {
        let span = max(block.lowerBound - 1, 0) ..< min(block.upperBound + 1, reordered.count)
        return !span.isEmpty && reordered[span].contains(where: isStandIn)
    }

    /// Missing from the bar, these have as often gone as folded, so they get no stand-in.
    nonisolated static func isTransientAppleItem(namespace: String) -> Bool {
        namespace == "com.apple.ScriptMonitor" || OverrideIndicatorQuiet.isIndicatorItem(namespace: namespace, bundleIdentifier: nil)
    }

    /// The engine reports the arrow's removal late, so a fresh read outranks it.
    @MainActor
    static func isArrowUp(itemManager: MenuBarItemManager, controller: any MenuBarSectionControlling) -> Bool {
        itemManager.itemDisplayID.map { itemManager.isNativeOverflowStillUp(controller, on: $0) } ?? false
    }

    @MainActor
    static func adding(
        to items: [MenuBarItem],
        in section: MenuBarSectionName,
        inventory: MenuBarItemCache,
        appState: AppState
    ) -> [MenuBarItem] {
        let controller = appState.menuBarManager.sectionController
        let experimental = appState.settings.layout.enableExperimentalSystemItemHiding
        return adding(
            to: items,
            in: section,
            order: controller.sectionItemOrder,
            concealed: controller.overflowHiddenIdentifiers,
            allowsAlwaysHidden: appState.settings.layout.enableAlwaysHiddenSection,
            present: Set(MenuBarSectionName.allCases.flatMap { inventory[$0] }.map(\.uniqueIdentifier)).union(appState.itemManager.retiredItemNames),
            runningBundleIDs: RunningBundleIDs.shared.current,
            arrowUp: isArrowUp(itemManager: appState.itemManager, controller: controller),
            nativeHiding: appState.itemManager.host.isNativeHidingActive(),
            isListableApple: { isListableApple($0, experimentalSystemItemHiding: experimental) },
            isGone: { isGone($0, concealed: controller.overflowHiddenIdentifiers.union(controller.effectivelyConcealedIdentifiers)) }
        )
    }

    /// An app switched off for now takes all its items off the bar, so none of them reads as gone.
    @MainActor
    static func isGone(_ identifier: String, concealed: Set<String>, sightings: CacheSightings = .shared) -> Bool {
        let namespace = FoldedAbsentees.namespace(of: identifier)
        guard !concealed.contains(where: { FoldedAbsentees.namespace(of: $0) == namespace }) else { return false }
        let launched = NSRunningApplication.runningApplications(withBundleIdentifier: namespace).compactMap(\.launchDate).max()
        return sightings.isGone(identifier, appLaunched: launched)
    }

    /// An Apple item never seen drawn gets no stand-in; see CacheSightings.
    @MainActor
    static func isListableApple(_ item: MenuBarItem, experimentalSystemItemHiding: Bool, sightings: CacheSightings = .shared) -> Bool {
        item.isMovable(experimentalSystemItemHiding: experimentalSystemItemHiding)
            && sightings.wasAppleItemDrawnRecently(item.uniqueIdentifier)
    }
}

/// Kept until an app starts or quits, since Layout lists every section on each redraw.
/// Observes runningApplications: the launch notifications skip apps without a Dock icon.
@MainActor
final class RunningBundleIDs {
    static let shared = RunningBundleIDs()

    private let read: @MainActor () -> Set<String>
    private var cached: Set<String>?
    private var observation: AnyObject?

    /// `observe` returns a token that keeps the observation alive.
    init(
        read: @escaping @MainActor () -> Set<String> = RunningBundleIDs.readRunning,
        observe: @MainActor (@escaping @MainActor @Sendable () -> Void) -> AnyObject? = RunningBundleIDs.observeRunning
    ) {
        self.read = read
        observation = observe { [weak self] in self?.cached = nil }
    }

    var current: Set<String> {
        if let cached {
            return cached
        }
        let fresh = read()
        cached = fresh
        return fresh
    }

    static func readRunning() -> Set<String> {
        NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }.itemOwnerNames
    }

    static func observeRunning(_ changed: @escaping @MainActor @Sendable () -> Void) -> AnyObject? {
        NSWorkspace.shared.observe(\.runningApplications) { _, _ in
            Task { @MainActor in changed() }
        }
    }
}
