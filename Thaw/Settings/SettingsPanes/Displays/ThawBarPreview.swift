//
//  ThawBarPreview.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import MenuBarModel
import SwiftUI
import ThawUI

/// Preview the bound layout with the items the real bar shows, in LayoutBarItemView tiles.
/// Center on the bar's colour at real-panel proportions; bound height and scroll overflow instead of widening the page.
struct ThawBarPreview: View {
    @Environment(AppState.self) private var appState
    let itemManager: MenuBarItemManager
    let layout: ThawBarLayout
    let gridColumns: Int

    /// Whether the Thaw Bar is enabled on the display being edited.
    let useThawBar: Bool
    /// The display being edited, when it is a real connected screen. nil
    /// for the new-display template or a disconnected display.
    let displayID: CGDirectDisplayID?
    /// The Thaw Bar item spacing saved for the display being edited.
    let itemSpacing: Double
    /// Whether the display being edited trims the space around each picture.
    let trimsItemMargins: Bool
    /// The Thaw Bar item size saved for the display being edited.
    let itemScale: Double
    /// Whether the display being edited shows names under the items.
    var showsItemNames = false
    /// The per-display choice; it only takes effect while Always Hidden is enabled.
    var useThawBarForAlwaysHidden = false

    private let maxBarHeight: CGFloat = 180

    /// The section previewed; Always Hidden is offered only while it is on.
    @State private var previewSection = MenuBarSection.Name.hidden

    /// The display the preview draws for, falling back to the first known
    /// screen for the new-display template.
    private var previewScreen: NSScreen? {
        if let displayID {
            return NSScreen.screen(for: displayID)
        }
        return NSScreen.managedScreens.first
    }

    /// Menu-bar height to use when no screen can be measured, the fallback the height estimate itself uses.
    private var fallbackMenuBarHeight: CGFloat {
        NSScreen.menuBarHeightFallback(notchHeight: nil)
    }

    /// The raw menu-bar height the real panel scales every glyph to.
    private var itemMaxHeight: CGFloat? {
        guard let screen = previewScreen else { return nil }
        let height = screen.getMenuBarHeightEstimate()
        return height > 0 ? height : nil
    }

    /// The real panel's gap between items.
    private var itemGap: CGFloat {
        itemSizing.itemSpacing(points: itemSpacing)
    }

    /// Scales the tiles the way the real panel scales its glyphs.
    private var itemSizing: ThawBarItemSize {
        ThawBarItemSize(fittingHeight: nil, scale: itemScale, displayScale: previewScreen?.backingScaleFactor ?? 2)
    }

    /// The real panel's vertical padding: a sliver on notched screens so a
    /// rounded shape clears the notch's corner radius, none elsewhere.
    private var verticalPadding: CGFloat {
        guard let screen = previewScreen else { return 0 }
        let hasRoundedShape = appState.appearanceManager.configuration.resolvedThawBarAppearance.hasRoundedShape
        return screen.hasNotch && hasRoundedShape ? 2 : 0
    }

    /// The content height the real panel bases its shape on: the menu-bar
    /// height, minus the inset when the shape is inset on a notched screen.
    private var contentHeight: CGFloat {
        guard let screen = previewScreen else { return fallbackMenuBarHeight }
        let menuBarHeight = screen.getMenuBarHeightEstimate()
        let configuration = appState.appearanceManager.configuration
        if configuration.shapeKind != .noShape, configuration.isInset, screen.hasNotch {
            return menuBarHeight - appState.appearanceManager.menuBarInsetAmount * 2
        }
        return menuBarHeight
    }

    private var itemLabel: ThawBarItemLabel? {
        showsItemNames ? ThawBarItemLabel(scale: itemSizing.scale) : nil
    }

    private var glyphRowHeight: CGFloat {
        itemSizing.rowHeight(fitting: contentHeight)
    }

    /// The height the real panel rounds its corners for: the content height, or a row's when items are drawn larger.
    private var cornerHeight: CGFloat {
        itemSizing.barHeight(fitting: contentHeight)
    }

    /// The real panel's bar height, with the names when they show.
    private var barHeight: CGFloat {
        max(cornerHeight, itemLabel?.itemHeight(inRow: glyphRowHeight) ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            if isAlwaysHiddenOn, !alwaysHiddenOnly {
                ThawPillPicker(
                    "Section",
                    selection: $previewSection,
                    values: [MenuBarSection.Name.hidden, .alwaysHidden]
                ) { $0 == .hidden ? "Hidden" : "Always Hidden" }
            }
            ThawBarPreviewStage(displayID: displayID) {
                previewBar
            }

            ThawBarPreviewFooter(useThawBar: useThawBar, displayID: displayID, alwaysHiddenOnly: alwaysHiddenOnly)
        }
        .task(id: previewScreen?.displayID) {
            guard let screen = previewScreen else { return }
            await ThawBarSettingsLink.sampleColors(for: screen.displayID) { [menuBar = appState.menuBarManager] in
                await menuBar.updateAverageColorInfoAsync(for: $0)
            }
        }
    }

    // MARK: - Preview bar

    @ViewBuilder
    private var previewBar: some View {
        let items = previewItems
        let images = resolvedImages(for: items)
        let appearance = appState.appearanceManager.configuration.resolvedThawBarAppearance
        let screen = previewScreen
        let sample = screen.flatMap { appState.menuBarManager.averageColors[$0.displayID] }
        let clipShape = ThawBarBorderShape.thawBarClip(
            height: cornerHeight,
            roundness: appearance.cornerRoundness
        )

        Group {
            if items.isEmpty {
                VStack(spacing: ThawSpacing.base) {
                    ThawBarPreviewEmptyMessage(section: shownSection)

                    Button("Open Layout") {
                        SettingsSearchNavigation.selectSidebarPane(
                            .menuBarLayout,
                            navigationState: appState.navigationState
                        )
                    }
                    .buttonStyle(.settingsGlass)
                }
                .padding(.vertical, ThawSpacing.inset)
                .frame(maxWidth: 320)
            } else if layout == .horizontal {
                // Match the real panel: bar-height row, base end gaps, and vertical padding only at a notch.
                arrangedItems(items, images: images)
                    .frame(height: barHeight)
            } else {
                arrangedItems(items, images: images)
                    .frame(maxHeight: maxBarHeight)
            }
        }
        .padding(.horizontal, ThawSpacing.base)
        .padding(.vertical, verticalPadding)
        .foregroundStyle(ThawBarAppearanceForeground.resolve(
            appearance: appearance,
            sampledInfo: sample,
            adaptiveInfo: sample,
            palette: screen.flatMap { appState.menuBarManager.wallpaperPalettes[$0.displayID] },
            screen: screen
        ))
        .background {
            ThawBarAppearanceBackground(
                appearance: appearance,
                sampledColor: sample?.color,
                adaptiveColor: sample?.color,
                palette: screen.flatMap { appState.menuBarManager.wallpaperPalettes[$0.displayID] },
                shape: clipShape
            )
        }
        .clipShape(clipShape)
        .overlay {
            if appearance.hasBorder {
                ThawBarBorderShape.thawBarBorder(
                    height: cornerHeight,
                    roundness: appearance.cornerRoundness,
                    borderWidth: CGFloat(appearance.borderWidth)
                )
                .stroke(lineWidth: CGFloat(appearance.borderWidth))
                .foregroundStyle(Color(cgColor: appearance.borderColor))
            }
        }
        .thawShadow(.raised, isVisible: appearance.hasShadow || appearance.backgroundHasShadow)
        .thawAnimation(ThawMotion.settle, value: layout)
        .thawAnimation(ThawMotion.quick, value: gridColumns)
        .thawAnimation(ThawMotion.quick, value: itemScale)
        .thawAnimation(ThawMotion.settle, value: showsItemNames)
        .thawAnimation(ThawMotion.settle, value: appearance.cornerRoundness)
        .thawAnimation(ThawMotion.settle, value: appearance.hasBorder)
    }

    @ViewBuilder
    private func arrangedItems(
        _ items: [MenuBarItem],
        images: [MenuBarItemTag: NSImage]
    ) -> some View {
        // Hug items and scroll only on overflow so the bar keeps real-panel sizing rather than stretching to the pane.
        switch layout {
        case .horizontal:
            let row = HStack(spacing: itemGap) {
                ForEach(items, id: \.tag) { item in tile(for: item, image: images[item.tag]) }
            }
            ViewThatFits(in: .horizontal) {
                row
                ScrollView(.horizontal, showsIndicators: false) { row }
            }
        case .vertical:
            let column = VStack(spacing: itemGap) {
                ForEach(items, id: \.tag) { item in tile(for: item, image: images[item.tag]) }
            }
            ViewThatFits(in: .vertical) {
                column
                ScrollView(.vertical, showsIndicators: false) { column }
            }
        case .grid:
            let grid = itemGrid(items, images: images)
            ViewThatFits(in: .vertical) {
                grid
                ScrollView(.vertical, showsIndicators: false) { grid }
            }
        }
    }

    /// Rows of gridColumns items with aligned columns, the way the real
    /// panel lays out its grid.
    private func itemGrid(
        _ items: [MenuBarItem],
        images: [MenuBarItemTag: NSImage]
    ) -> some View {
        let columnCount = max(2, gridColumns)
        let rows = items.chunks(ofCount: columnCount)
        return Grid(horizontalSpacing: itemGap, verticalSpacing: itemGap) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(row, id: \.tag) { item in tile(for: item, image: images[item.tag]) }
                }
            }
        }
    }

    @ViewBuilder
    private func tile(for item: MenuBarItem, image: NSImage?) -> some View {
        if let itemLabel {
            ThawBarLabeledItem(
                name: GroupFolders.label(for: item.tag) ?? MenuBarItemDisplayName.displayName(for: item),
                label: itemLabel,
                glyphWidth: image.map { itemSizing.scaledGlyphSize($0.size).width } ?? 0,
                rowHeight: glyphRowHeight
            ) { icon(for: image) }
        } else {
            icon(for: image)
        }
    }

    @ViewBuilder
    private func icon(for image: NSImage?) -> some View {
        if let image {
            // Preserve the editor tile's colors and, at 100%, its exact pixels.
            let size = itemSizing.scaledGlyphSize(image.size)
            Image(nsImage: image)
                .renderingMode(.original)
                .interpolation(.high)
                .antialiased(true)
                .resizable()
                .frame(width: size.width, height: size.height)
        } else {
            MenuBarItemPlaceholderIcon(length: itemSizing.rowHeight(fitting: itemMaxHeight ?? fallbackMenuBarHeight))
        }
    }

    // MARK: - Item sourcing

    private var isAlwaysHiddenOn: Bool {
        appState.settings.layout.isAlwaysHiddenSectionEnabled
    }

    private var alwaysHiddenOnly: Bool {
        !useThawBar && useThawBarForAlwaysHidden && isAlwaysHiddenOn
    }

    /// The section shown, falling back to Hidden once Always Hidden is turned off.
    private var shownSection: MenuBarSection.Name {
        if alwaysHiddenOnly { return .alwaysHidden }
        return isAlwaysHiddenOn ? previewSection : .hidden
    }

    private var previewItems: [MenuBarItem] {
        let items = ThawBarItems.items(
            in: shownSection,
            itemManager: itemManager,
            menuBarManager: appState.menuBarManager
        )
        return appState.groupFolders.listing(items, in: shownSection, .init(appState: appState), hidesMembers: true)
    }

    /// Share the editor renderer's captures, app-icon fallback, oversize rule, system-item padding, and tint.
    /// With trimming on, a picture loses its transparent sides as in the real panel; an app icon keeps them.
    private func resolvedImages(for items: [MenuBarItem]) -> [MenuBarItemTag: NSImage] {
        items.reduce(into: [MenuBarItemTag: NSImage]()) { result, item in
            let tile = LayoutBarItemView.renderedTile(for: item, in: shownSection, appState: appState, magnification: itemSizing.scale)
            result[item.tag] = trimsItemMargins && showsPicture(item) ? Self.trimmingSides(of: tile) : tile
        }
    }
}

extension ThawBarPreview {
    /// Whether the tile for item is its picture rather than an app icon, by the rule renderedTile follows.
    private func showsPicture(_ item: MenuBarItem) -> Bool {
        let capture = appState.imageCache.image(for: item.tag)
        return capture != nil
            && !LayoutBarItemView.prefersFallback(for: item, in: shownSection, appState: appState, capture: capture)
    }

    /// The tile without the fully transparent columns at its sides, the way the
    /// real panel trims a picture, or the tile itself when there is nothing to trim.
    static func trimmingSides(of tile: NSImage) -> NSImage {
        guard let image = tile.cgImage(forProposedRect: nil, context: nil, hints: nil), image.width > 0,
              let trimmed = image.trimmingTransparency(around: [.minXEdge, .maxXEdge]),
              trimmed.width < image.width
        else {
            return tile
        }
        let pointsPerPixel = tile.size.width / CGFloat(image.width)
        return NSImage(cgImage: trimmed, size: CGSize(width: CGFloat(trimmed.width) * pointsPerPixel, height: tile.size.height))
    }
}
