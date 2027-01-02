//
//  LayoutBarsLoading.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import MenuBarModel
import SwiftUI
import ThawUI

/// What stands in for the layout bars while there is nothing to drag.
///
/// Shared by the full Layout pane and Simple Mode so both wait, fade, and
/// explain the same way. Three states, one component: the shared
/// ThawEmptyState owns the spinner-or-symbol swap, the type ramp, and
/// the centering.
///
/// Missing dividers are worth telling apart: they usually reappear once Thaw
/// places them, so their caption says where to look if they don't. Screen
/// Recording is only for pictures, so a missing grant never explains an empty list.
struct LayoutBarsLoading: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppState.self) private var appState
    let itemManager: MenuBarItemManager
    /// Tests pass their own, since the app's reads the live bar.
    private let preload: (() async -> Void)?
    private let loadTimeout: Duration
    @State private var loadDeadlineReached = false
    /// Counts presses of Try Again, each of which loads anew.
    @State private var attempt = 0
    @State private var placementBlock: ControlItem.PlacementBlock?

    private let diagLog = DiagLog(category: "MenuBarLayoutPane")

    init(
        itemManager: MenuBarItemManager,
        loadTimeout: Duration = .seconds(3),
        preload: (() async -> Void)? = nil
    ) {
        self.itemManager = itemManager
        self.loadTimeout = loadTimeout
        self.preload = preload
    }

    private struct LoadPass: Equatable {
        var hasItems: Bool
        var attempt: Int
    }

    private var hasItems: Bool {
        // hasNoManagedItems is a stored Bool maintained at the cache's
        // write site, so this both skips materializing managedItems and
        // narrows what the pane observes to the answer it actually asked for.
        !itemManager.inventory.hasNoManagedItems && appState.mirroredLayout?.isReady != false
    }

    func body(content: Content) -> some View {
        content
            .thawAnimation(ThawMotion.settle) { content in
                content.opacity(hasItems ? 1 : 0.75)
            }
            .allowsHitTesting(hasItems)
            .overlay {
                if !hasItems {
                    loadingOverlay
                        .transition(layoutTransition)
                }
            }
            .task(id: LoadPass(hasItems: hasItems, attempt: attempt)) {
                await loadItemsIfNeeded()
            }
            .task {
                guard let item = appState.menuBarManager.controlItem(withName: .visible) else { return }
                for await block in item.$placementBlock.values {
                    placementBlock = block
                }
            }
    }

    @ViewBuilder
    private var loadingOverlay: some View {
        if loadDeadlineReached {
            if (appState.mirroredLayout?.conditions.placementBlock ?? placementBlock) == .menuBarFull {
                // Nothing loads while the icon has no place, and nothing in System Settings explains a full bar.
                ThawEmptyState(
                    systemImage: "exclamationmark.triangle",
                    title: ThawPlacementWarning.title(for: .menuBarFull),
                    caption: ThawPlacementWarning.message(for: .menuBarFull)
                )
                .transition(layoutTransition)
            } else if itemManager.areControlItemsMissing {
                ThawEmptyState(
                    systemImage: "exclamationmark.triangle",
                    title: "The section dividers are not on the menu bar yet",
                    caption: LocalizedStringResource(
                        "\(Constants.displayName) is trying to place them. If this stays for more than a few seconds, check System Settings \(Constants.menuArrow) Menu Bar for a divider that macOS has hidden.",
                        comment: "Layout pane caption while Thaw's own dividers are off the bar. Placement usually completes on its own; System Settings only matters if macOS hid a divider."
                    )
                )
                .transition(layoutTransition)
            } else {
                ThawEmptyState(
                    systemImage: "menubar.rectangle",
                    title: "Couldn’t load menu bar items",
                    caption: "If the bars stay empty, quit \(Constants.displayName) and open it again.",
                    actionTitle: "Try Again",
                    action: { attempt += 1 }
                )
                .transition(layoutTransition)
            }
        } else {
            ThawEmptyState(
                systemImage: "menubar.rectangle",
                title: "Loading menu bar items…",
                isLoading: true
            )
            .transition(layoutTransition)
        }
    }

    private var layoutTransition: AnyTransition {
        .fade(reduceMotion: reduceMotion, animation: ThawMotion.settle)
    }

    /// The deadline covers every load, so the spinner always resolves.
    private func loadItemsIfNeeded() async {
        loadDeadlineReached = false
        guard !hasItems else { return }

        diagLog.debug("Preloading menu bar layout caches (attempt \(self.attempt))")
        async let preloadCaches: Void = preloadLayoutCaches()
        try? await Task.sleep(for: loadTimeout)

        if !Task.isCancelled, !hasItems {
            loadDeadlineReached = true
            diagLog.error("Menu bar layout failed to load items after \(self.loadTimeout). cacheItems: \(itemManager.managedItems.count), images: \(appState.imageCache.capturesByTag.count), displayID: \(self.itemManager.itemDisplayID.map { "\($0)" } ?? "nil")")
        }
        await preloadCaches
    }

    private func preloadLayoutCaches() async {
        if let preload {
            await preload()
        } else if let remote = appState.layoutRemote {
            _ = try? await remote.perform(.load)
        } else {
            await Self.load(itemManager: itemManager, imageCache: appState.imageCache)
        }
    }

    /// Reads the items, then takes their pictures, which does nothing without Screen Recording.
    static func load(itemManager: MenuBarItemManager, imageCache: MenuBarItemImageCache) async {
        await itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
        guard !Task.isCancelled else { return }

        await imageCache.recaptureNow(sections: MenuBarSection.Name.allCases)
    }
}

extension View {
    /// Fades the bars and shows the shared loading, failed, or
    /// missing-dividers state until the item cache has something to drag.
    func layoutBarsLoading(itemManager: MenuBarItemManager) -> some View {
        modifier(LayoutBarsLoading(itemManager: itemManager))
    }
}
