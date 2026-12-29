//
//  ThawBarContentView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// What the keyboard highlight has to follow: the item count and layout.
private struct KeyboardLayoutKey: Equatable {
    let ids: [String]
    let layout: ThawBarLayout
    let columns: Int
}

/// The bar's one highlight, drawn behind its items.
struct ThawBarHighlight: ViewModifier {
    let item: String?
    let isPressed: Bool

    func body(content: Content) -> some View {
        content.thawGlidingHighlight(
            item,
            strength: isPressed ? .selected : .hover,
            in: RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous)
        )
    }
}

struct ThawBarContentView: View {
    let host: any ThawBarHost
    let source: any ThawBarSource
    let keyboardFocus: ThawBarKeyboardFocus
    /// The bar this content is in, closed before an item opens; nil where there is none, as in tests.
    weak var panel: ThawBarPanel?
    @State var frame = CGRect.zero
    @State var scrollIndicatorsFlashTrigger = 0
    @State var cacheGracePeriodActive = true
    @State var loadingTimedOut = false
    /// The item under the pointer, by identifier.
    @State private var hoveredItem: String?
    @State private var isPressingItem = false

    let screen: NSScreen
    let section: MenuBarSectionName
    /// False once the bar has closed, so its beam stops with it and eases in again at the next open.
    var isOpen = true
    /// Inside the menu bar the items stand in one row at the menu bar's own size, with no backdrop, border or beam.
    var isInMenuBar = false

    private var outline: ThawBarOutline {
        host.outline
    }

    /// The layout and item sizing saved for this bar's display.
    var arrangement: ThawBarArrangement {
        var arrangement = host.arrangement(on: screen.thawBarDisplayID)
        if isInMenuBar {
            arrangement.layout = .horizontal
            arrangement.itemScale = 1
            arrangement.showsItemNames = false
        }
        return arrangement
    }

    var layout: ThawBarLayout {
        arrangement.layout
    }

    var gridColumns: Int {
        arrangement.gridColumns
    }

    var itemSpacing: CGFloat {
        itemSizing.itemSpacing(points: arrangement.itemSpacing)
    }

    var horizontalPadding: CGFloat {
        ThawSpacing.base
    }

    var verticalPadding: CGFloat {
        if layout == .list { return ThawSpacing.compact }
        return !isInMenuBar && host.hasNotch(screen) && outline.hasRoundedShape ? 2 : 0
    }

    var contentHeight: CGFloat {
        let menuBarHeight = host.menuBarHeight(on: screen)
        if !isInMenuBar, outline.notchInset > 0, host.hasNotch(screen) {
            return menuBarHeight - outline.notchInset * 2
        }
        return menuBarHeight
    }

    var itemMaxHeight: CGFloat? {
        // Preserve native icon height regardless of shape insets; the clip trims overflow.
        let menuBarHeight = host.menuBarHeight(on: screen)
        return menuBarHeight > 0 ? menuBarHeight : nil
    }

    /// Cap vertical and grid content to keep the panel within the visible screen.
    private var maxContentHeight: CGFloat {
        let menuBarHeight = host.menuBarHeight(on: screen)
        let available = (screen.frame.maxY - menuBarHeight) - screen.visibleFrame.minY
        let totalPadding: CGFloat = 10 + verticalPadding * 2
        return max(available - totalPadding, contentHeight)
    }

    private func totalContentHeight(items: [MenuBarItem]) -> CGFloat {
        // A message takes the place of the items.
        guard !items.isEmpty else { return barHeight }
        switch layout {
        case .horizontal, .split:
            return barHeight
        case .vertical:
            return CGFloat(items.count) * itemRowHeight
        case .list:
            return CGFloat(items.count) * itemRowHeight + CGFloat(items.count - 1) * itemSpacing
        case .grid:
            let rowCount = Int(ceil(Double(items.count) / Double(gridColumns)))
            return CGFloat(rowCount) * itemRowHeight
        }
    }

    private var clipShape: ThawBarBorderShape {
        ThawBarBorderShape.thawBarClip(height: cornerHeight, roundness: outline.cornerRoundness)
    }

    func itemView(
        for item: MenuBarItem,
        image: MenuBarItemDisplayImage?,
        at index: Int,
        listColumns: ThawBarListColumns? = nil
    ) -> ThawBarItemView {
        ThawBarItemView(
            source: source,
            host: host,
            panel: panel,
            entry: ThawBarEntry(item: item),
            section: section,
            displayID: screen.thawBarDisplayID,
            sizing: itemSizing,
            label: itemLabel,
            glyphRowHeight: glyphRowHeight,
            listStyle: listColumns.map { ThawBarItemListStyle(columns: $0, metrics: listMetrics, height: itemRowHeight) },
            tooltipDelay: host.tooltipDelay,
            displayImage: image,
            isKeyboardFocused: keyboardFocus.index == index,
            activationRequest: keyboardFocus.activationRequest,
            onHoverChange: { hovering in
                if hovering {
                    hoveredItem = item.uniqueIdentifier
                    keyboardFocus.pointerEntered(index)
                } else if hoveredItem == item.uniqueIdentifier {
                    hoveredItem = nil
                }
            },
            onPressChange: { isPressingItem = $0 },
            moves: source.canReorder ? ThawBarMove.actions(in: layout) : [],
            onMove: { [weak panel] in panel?.arrange($0, itemID: item.uniqueIdentifier) }
        )
    }

    func highlight(among items: [MenuBarItem]) -> ThawBarHighlight {
        ThawBarHighlight(
            item: Self.highlighted(items, hovered: hoveredItem, keyboardIndex: keyboardFocus.index) { source.isOpen(ThawBarEntry(item: $0)) },
            isPressed: isPressingItem
        )
    }

    /// The keyboard's item, or else the one under the pointer, if it is still in the bar. An open folder has its own fill, and two would stack.
    static func highlighted(_ items: [MenuBarItem], hovered: String?, keyboardIndex: Int?, isOpen: (MenuBarItem) -> Bool) -> String? {
        let item = if let keyboardIndex {
            items.indices.contains(keyboardIndex) ? items[keyboardIndex] : nil
        } else {
            items.first { $0.uniqueIdentifier == hovered }
        }
        return item.flatMap { isOpen($0) ? nil : $0.uniqueIdentifier }
    }

    /// Resolve each picture once by tag, shared by layout measurement and drawing.
    func resolvedImages(items: [MenuBarItem]) -> [MenuBarItemTag: MenuBarItemDisplayImage] {
        items.reduce(into: [MenuBarItemTag: MenuBarItemDisplayImage]()) { images, item in
            images[item.tag] = source.picture(for: ThawBarEntry(item: item))
        }
    }

    var body: some View {
        // Pictures are keyed by item tag, so the layout works with the entries' items.
        let items = source.entries(on: screen.thawBarDisplayID).map(\.item)
        let outline = self.outline
        Group {
            if isInMenuBar {
                host.menuBarChrome(paddedContent(items: items), on: screen)
                    // Clicks fall through a window where it is fully clear.
                    .background(Color.black.opacity(0.01))
            } else if isInPieces(items) {
                content(items: items)
            } else {
                glass { paddedContent(items: items) }
            }
        }
        .padding(Self.floatInset)
        // The panel supplies the shadow; another here enters its alpha mask and adds a second contour.
        // show() sets it, and this follows a change while the bar is open.
        .onChange(of: outline.castsShadow) { _, castsShadow in
            panel?.morph.setShadow(castsShadow && !isInMenuBar)
            panel?.invalidateShadow()
        }
        .frame(maxWidth: screen.frame.width)
        .fixedSize(horizontal: true, vertical: layout.isRow)
        // Keep keyboard focus in range and map arrows to the current layout.
        .onChange(of: KeyboardLayoutKey(ids: items.map(\.uniqueIdentifier), layout: layout, columns: gridColumns), initial: true) { _, key in
            let arrangement: ThawBarKeyboardFocus.Arrangement = switch key.layout {
            case .horizontal, .split: .row
            case .vertical, .list: .column
            case .grid: .grid(columns: key.columns)
            }
            keyboardFocus.update(itemCount: key.ids.count, arrangement: arrangement)
            keyboardFocus.itemsDidChange(key.ids)
        }
        .onAppear {
            Self.diagLog.notice("""
            ThawBarContentView appeared: \
            displayID=\(screen.thawBarDisplayID) \
            backingScaleFactor=\(Double(screen.backingScaleFactor)) \
            hasNotch=\(host.hasNotch(screen)) \
            contentHeight=\(Double(contentHeight)) \
            itemMaxHeight=\(Double(itemMaxHeight ?? 0)) itemScale=\(Double(itemSizing.scale)) \
            menuBarHeight=\(Double(host.menuBarHeight(on: screen))) \
            layout=\(String(describing: layout)) \
            items=\(items.count) \
            section=\(section.logString)
            """)
        }
        .onFrameChange(update: $frame)
        .task(id: section) {
            cacheGracePeriodActive = true
            loadingTimedOut = false
            try? await Task.sleep(for: .milliseconds(600))
            cacheGracePeriodActive = false
            try? await Task.sleep(for: .seconds(2))
            loadingTimedOut = true
        }
    }

    static let diagLog = DiagLog(category: "ThawBar.Content")

    /// The inset around the glass that makes it read as a floating bar.
    static let floatInset: CGFloat = 5

    /// The host's backdrop and ink around content, clipped here so its own view needn't, with the border and beam.
    func glass(@ViewBuilder _ content: () -> some View) -> some View {
        let clipShape = self.clipShape
        return ZStack {
            host.chrome(
                content()
                    // On the host's backdrop and under the items.
                    .background { beam(.spill, along: clipShape) },
                shape: clipShape,
                on: screen
            )
            .clipShape(clipShape)

            if let border = outline.border {
                // Trace the clip; omit the square-corner top edge to avoid the display's rounded-corner clipping.
                ThawBarBorderShape.thawBarBorder(
                    height: cornerHeight,
                    roundness: outline.cornerRoundness,
                    borderWidth: border.width
                )
                .stroke(lineWidth: border.width)
                .foregroundStyle(Color(cgColor: border.color))
            }
        }
        .overlay { beam(.edge, along: clipShape) }
    }

    private func paddedContent(items: [MenuBarItem]) -> some View {
        Group {
            if layout.isRow {
                content(items: items).frame(height: barHeight)
            } else {
                content(items: items)
                    .frame(height: min(totalContentHeight(items: items), maxContentHeight))
            }
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, verticalPadding)
    }

    @ViewBuilder
    private func beam(_ part: SearchFieldBeamView<ThawBarBorderShape>.Part, along shape: ThawBarBorderShape) -> some View {
        if isOpen, !isInMenuBar, outline.beam != .off {
            SearchFieldBeamView(outline: shape, beam: outline.beam, part: part)
        }
    }

    @ViewBuilder
    private func content(items: [MenuBarItem]) -> some View {
        // App-icon fallbacks keep the bar usable with Accessibility alone, without a screen-recording gate.
        if items.isEmpty, let emptyState = source.emptyState {
            emptyRow(emptyState, items: items)
        } else if !source.hasFoundItems {
            notFoundRow
        } else if !source.canShowPictures {
            unableToShowRow(items: items)
        } else {
            arrangedItems(items)
        }
    }
}
