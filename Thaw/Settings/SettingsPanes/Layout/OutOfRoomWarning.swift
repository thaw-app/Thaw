//
//  OutOfRoomWarning.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The Layout pane's warning while macOS hides items it has no room for on the bar.
struct OutOfRoomWarning: View {
    /// The Visible items macOS is not drawing, or empty when Thaw cannot tell which.
    let hiddenItemNames: [String]
    @Environment(AppState.self) private var appState: AppState?

    var body: some View {
        let offersMove = Self.offersMove(namedItems: hiddenItemNames, canMove: appState != nil)
        SettingsWarningPill(
            title: "Some items don’t fit in the menu bar",
            message: Self.message(naming: hiddenItemNames),
            systemImage: "exclamationmark.triangle.fill",
            tint: .orange,
            actionTitle: offersMove ? "Move to Hidden" : nil,
            action: offersMove ? {
                if let appState { Self.moveNotDrawnItemsToHidden(appState: appState) }
            } : nil
        )
    }

    /// The button needs items to move: an overflow Thaw can't attribute names nothing.
    static func offersMove(namedItems: [String], canMove: Bool) -> Bool {
        canMove && !namedItems.isEmpty
    }

    /// Moves the Visible items macOS is hiding for lack of room into Hidden, as the pane's other hints do.
    static func moveNotDrawnItemsToHidden(appState: AppState) {
        let items = LayoutBanner.itemsNotDrawn(
            visibleItems: appState.itemInventory.managedItems(for: .visible),
            notDrawnTags: appState.itemInventory.itemsNotShownOnBarTags
        )
        guard !items.isEmpty else { return }
        LayoutItemMoves.move(items, to: .hidden, appState: appState)
    }

    static func message(naming names: [String]) -> LocalizedStringResource {
        guard !names.isEmpty else {
            return "macOS is hiding items it has no room for on this display. Move some items to Hidden to make room."
        }
        let list = names.formatted(.list(type: .and))
        return "macOS is hiding items it has no room for on this display, including \(list). Move some items to Hidden to make room."
    }
}

#if DEBUG
    /// With item names and an app state the warning offers Move to Hidden. The preview app state has no
    /// items, so the button moves nothing. Without names, or without an app state, it only explains.
    #Preview("Some items don’t fit") {
        SettingsPagePreview { _ in
            VStack(alignment: .leading, spacing: ThawSpacing.row) {
                OutOfRoomWarning(hiddenItemNames: ["Weather", "Music"])
                OutOfRoomWarning(hiddenItemNames: [])
            }
            .padding()
        }
    }
#endif

/// What macOS leaves off the bar the Layout pane shows.
struct BarShortfall: Equatable {
    /// macOS's overflow arrows have been on the display for outOfRoomSettle: it has no room for every item.
    var isOutOfRoom = false
    /// The Visible items macOS is not drawing for lack of room, by name.
    var namesNotDrawn: [String] = []
    /// The Visible items macOS leaves off a bar that has room, under the Standard hiding method.
    var hiddenByMacOS: [HiddenByMacOSWarning.Item] = []

    /// How long the overflow arrow has to stay before Layout warns about it. Showing hidden items fills the bar
    /// for a moment, whether the person does it or Thaw does to take their pictures.
    static let outOfRoomSettle: Duration = .seconds(3)

    /// How much longer to wait before warning about an overflow that appeared at since: zero once it has stayed
    /// for outOfRoomSettle, nil while there is none.
    static func outOfRoomWait(since: ContinuousClock.Instant?, now: ContinuousClock.Instant) -> Duration? {
        guard let since else { return nil }
        return max(.zero, outOfRoomSettle - since.duration(to: now))
    }
}

/// Watches macOS's overflow for the display the bars show, so cache walks do not re-diff the whole pane.
struct OutOfRoomSync: ViewModifier {
    let itemInventory: MenuBarItemInventory
    let presence: NativeOverflowPresence
    /// Native hiding holds no restriction, so an item it leaves undrawn has some other cause.
    var usesNativeHiding = false
    let sync: (BarShortfall) -> Void

    func body(content: Content) -> some View {
        let since = presence.since(on: itemInventory.itemDisplayID)
        content.onChange(of: since, initial: true) {
            report(since)
        }
        .onChange(of: itemInventory.itemsNotShownOnBarTags) {
            report(since)
        }
        .onChange(of: usesNativeHiding) {
            report(since)
        }
        .task(id: since) {
            guard let wait = BarShortfall.outOfRoomWait(since: since, now: .now), wait > .zero else { return }
            try? await Task.sleep(for: wait)
            if !Task.isCancelled {
                report(since)
            }
        }
    }

    private func report(_ since: ContinuousClock.Instant?) {
        sync(BarShortfall.current(since: since, itemInventory: itemInventory, usesNativeHiding: usesNativeHiding))
    }
}

extension BarShortfall {
    /// What macOS leaves off the bar now, for an overflow that appeared at since. While the overflow is settling
    /// nothing is reported: an item it leaves off is not one macOS hides.
    static func current(
        since: ContinuousClock.Instant?,
        itemInventory: MenuBarItemInventory,
        usesNativeHiding: Bool,
        now: ContinuousClock.Instant = .now
    ) -> BarShortfall {
        let isOutOfRoom = outOfRoomWait(since: since, now: now) == .zero
        let visible = itemInventory.managedItems(for: .visible)
        let tags = itemInventory.itemsNotShownOnBarTags
        let hiddenByMacOS = since != nil || usesNativeHiding
            ? []
            : HiddenByMacOSWarning.items(for: LayoutBanner.itemsNotDrawn(visibleItems: visible, notDrawnTags: tags))
        return BarShortfall(
            isOutOfRoom: isOutOfRoom,
            namesNotDrawn: isOutOfRoom ? LayoutBanner.namesNotDrawn(visibleItems: visible, notDrawnTags: tags) : [],
            hiddenByMacOS: hiddenByMacOS
        )
    }
}
