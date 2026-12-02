//
//  ThawBarContentView+Status.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// The rows the bar shows instead of items: loading, empty, and the two failures.
extension ThawBarContentView {
    /// Hides the current section first, so the link's window isn't covered by the bar.
    private func follow(_ action: ThawBarAction) {
        menuBarManager.section(withName: section)?.hide()
        action.perform()
    }

    /// Link blue may miss 4.5:1 on sampled wallpaper; use an underline for the affordance.
    private func link(_ action: ThawBarAction) -> some View {
        Button {
            follow(action)
        } label: {
            Text(action.title)
                .underline()
                .padding(.horizontal, ThawSpacing.tight)
                .padding(.vertical, ThawSpacing.hairline)
        }
        .buttonStyle(.plain)
        .thawRowHover()
    }

    private var loadingRow: some View {
        Text("Loading menu bar items…")
            .transition(.opacity)
    }

    /// The source's failure link, often to settings for a missing permission, follows the message.
    @ViewBuilder
    private func failureRow(_ message: Text) -> some View {
        message
            .transition(.opacity)
        if let action = source.failureAction {
            link(action)
        }
    }

    /// A bar with no entries: loading during the grace period, then the source's message and link.
    func emptyRow(_ emptyState: ThawBarEmptyState, items: [MenuBarItem]) -> some View {
        HStack {
            if cacheGracePeriodActive {
                loadingRow
            } else {
                Text(emptyState.message)
                    .transition(.opacity)
                if let action = emptyState.action {
                    link(action)
                }
            }
        }
        .thawAnimation(ThawMotion.quick, value: cacheGracePeriodActive)
        .padding(.horizontal, ThawSpacing.row)
        .onChange(of: cacheGracePeriodActive) {
            Self.diagLog.debug("ThawBar content: grace period changed to \(self.cacheGracePeriodActive) for section \(self.section.logString), items still empty: \(items.isEmpty)")
        }
        .onChange(of: loadingTimedOut) {
            // Empty sections are not stalled loads; the timeout is diagnostic only here.
            Self.diagLog.debug("ThawBar content: loading timeout changed to \(self.loadingTimedOut) for section \(self.section.logString), items still empty: \(items.isEmpty)")
        }
        .onAppear {
            Self.diagLog.debug("ThawBar content: showing '\(self.cacheGracePeriodActive ? "Loading…" : "No items")' for section \(self.section.logString) (grace period active: \(self.cacheGracePeriodActive))")
        }
    }

    /// No menu bar items found at all: loading, then a failure once loading times out.
    var notFoundRow: some View {
        HStack {
            if loadingTimedOut {
                failureRow(Text("Couldn’t load menu bar items"))
            } else {
                loadingRow
            }
        }
        .thawAnimation(ThawMotion.quick, value: loadingTimedOut)
        .padding(.horizontal, ThawSpacing.row)
        .onChange(of: loadingTimedOut) {
            Self.diagLog.warning("ThawBar content: loading timeout changed to \(self.loadingTimedOut), itemCache.managedItems is still EMPTY")
        }
        .onAppear {
            Self.diagLog.warning("ThawBar content: showing 'Loading menu bar items…', itemCache.managedItems is EMPTY. This means the item cache has never been populated.")
        }
    }

    /// Items found but no pictures to draw them with: loading, then a final failure.
    func unableToShowRow(items: [MenuBarItem]) -> some View {
        HStack {
            if loadingTimedOut, !cacheGracePeriodActive {
                // Final state: no further automatic retry.
                failureRow(Text("Couldn’t show menu bar items"))
            } else {
                loadingRow
            }
        }
        .thawAnimation(ThawMotion.quick, value: cacheGracePeriodActive)
        .thawAnimation(ThawMotion.quick, value: loadingTimedOut)
        .padding(.horizontal, ThawSpacing.row)
        .onChange(of: loadingTimedOut) {
            Self.diagLog.warning("ThawBar content: hasNoRenderableItems timeout changed to \(self.loadingTimedOut) for section \(self.section.logString)")
        }
        .onAppear {
            Self.diagLog.warning("ThawBar content: showing '\(self.cacheGracePeriodActive ? "Loading…" : "Unable to display")' for section \(self.section.logString), the source can't show pictures (grace period active: \(self.cacheGracePeriodActive), loadingTimedOut: \(self.loadingTimedOut), items in section: \(items.count))")
        }
    }
}
