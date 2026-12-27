//
//  ThawBarRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// Which items a row shows in the room it has. The last ones give way first.
public nonisolated struct ThawBarRowFit: Equatable, Sendable {
    public static let padding: CGFloat = 4
    public static let moreWidth: CGFloat = 22

    /// How many items the row shows, counted from its first.
    public var count: Int
    public var hidesSome: Bool
    public var width: CGFloat

    /// Nil when there is nothing to show, or no room for one item.
    public static func best(widths: [CGFloat], spacing: CGFloat, room: CGFloat) -> Self? {
        guard !widths.isEmpty else { return nil }
        for count in stride(from: widths.count, through: 1, by: -1) {
            let hidesSome = count < widths.count
            let items = widths.prefix(count).reduce(0, +) + CGFloat(count - 1) * spacing
            let width = (items + (hidesSome ? moreWidth + spacing : 0) + padding * 2).rounded(.up)
            if width <= room {
                return Self(count: count, hidesSome: hidesSome, width: width)
            }
        }
        return nil
    }
}

/// The widths of a row's pictures, in order, and the space between them.
public nonisolated struct ThawBarRowWidths: Equatable, Sendable {
    public var items: [CGFloat]
    public var spacing: CGFloat

    public init(items: [CGFloat], spacing: CGFloat) {
        self.items = items
        self.spacing = spacing
    }

    public func fit(in room: CGFloat) -> ThawBarRowFit? {
        .best(widths: items, spacing: spacing, room: room)
    }
}

/// A Thaw Bar's items in one row at the menu bar's own size, for a window that stays in the menu bar.
public struct ThawBarRow: View {
    private let source: any ThawBarSource
    private let host: any ThawBarHost
    private let section: MenuBarSectionName
    private let screen: NSScreen
    private let fit: ThawBarRowFit
    private let showMore: () -> Void
    @State private var hovered: String?
    @State private var isPressing = false
    @State private var menuAnchor = ThawBarMenuAnchor()

    public init(
        source: any ThawBarSource,
        host: any ThawBarHost,
        section: MenuBarSectionName,
        screen: NSScreen,
        fit: ThawBarRowFit,
        showMore: @escaping () -> Void
    ) {
        self.source = source
        self.host = host
        self.section = section
        self.screen = screen
        self.fit = fit
        self.showMore = showMore
    }

    /// Read inside Observations to follow what changes the row: its items, their pictures and their spacing.
    public static func widths(of source: any ThawBarSource, host: any ThawBarHost, on screen: NSScreen) -> ThawBarRowWidths {
        let sizing = sizing(host, screen)
        return ThawBarRowWidths(
            items: pictured(source, screen).map { sizing.glyphSize(for: $0.image).width },
            spacing: spacing(host, screen)
        )
    }

    public var body: some View {
        let shown = Self.pictured(source, screen).prefix(fit.count)
        HStack(spacing: Self.spacing(host, screen)) {
            ForEach(shown, id: \.entry.id) { item in
                ThawBarItemView(
                    source: source,
                    host: host,
                    menuAnchor: menuAnchor,
                    entry: item.entry,
                    section: section,
                    displayID: screen.thawBarDisplayID,
                    sizing: Self.sizing(host, screen),
                    tooltipDelay: host.tooltipDelay,
                    displayImage: item.image,
                    onHoverChange: { hovering in
                        if hovering {
                            hovered = item.entry.id
                        } else if hovered == item.entry.id {
                            hovered = nil
                        }
                    },
                    onPressChange: { isPressing = $0 }
                )
            }
            if fit.hidesSome {
                Button(action: showMore) {
                    Image(systemName: "ellipsis")
                        .frame(width: ThawBarRowFit.moreWidth)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show all items")
            }
        }
        .modifier(ThawBarHighlight(item: hovered, isPressed: isPressing))
        .padding(.horizontal, ThawBarRowFit.padding)
        .frame(width: fit.width)
        .frame(maxHeight: .infinity)
        // Clicks fall through a window where it is fully clear.
        .background(Color.black.opacity(0.01))
        .background(ThawBarMenuAnchorView(anchor: menuAnchor))
    }

    /// An item without a picture draws nothing, so it takes no room either.
    private static func pictured(_ source: any ThawBarSource, _ screen: NSScreen) -> [(entry: ThawBarEntry, image: MenuBarItemDisplayImage)] {
        source.entries(on: screen.thawBarDisplayID).compactMap { entry in
            source.picture(for: entry).map { (entry, $0) }
        }
    }

    private static func sizing(_ host: any ThawBarHost, _ screen: NSScreen) -> ThawBarItemSize {
        let height = host.menuBarHeight(on: screen)
        return ThawBarItemSize(
            fittingHeight: height > 0 ? height : nil,
            displayScale: screen.backingScaleFactor,
            trimsCapturePadding: host.arrangement(on: screen.thawBarDisplayID).trimsItemMargins
        )
    }

    private static func spacing(_ host: any ThawBarHost, _ screen: NSScreen) -> CGFloat {
        sizing(host, screen).itemSpacing(points: host.arrangement(on: screen.thawBarDisplayID).itemSpacing)
    }
}

/// The window a row is in, which VoiceOver's Show Menu needs to place an item's menu.
@MainActor
final class ThawBarMenuAnchor {
    weak var view: NSView?
}

private struct ThawBarMenuAnchorView: NSViewRepresentable {
    let anchor: ThawBarMenuAnchor

    func makeNSView(context _: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context _: Context) {
        anchor.view = view
    }
}
