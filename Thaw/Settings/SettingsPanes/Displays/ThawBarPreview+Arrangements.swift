//
//  ThawBarPreview+Arrangements.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// The preview's split bar and list, and the look both share with the other arrangements.
extension ThawBarPreview {
    func splitBar(_ items: [MenuBarItem], images: [MenuBarItemTag: NSImage]) -> some View {
        let groups = appState.itemGroupManager.resolvedGroups(for: items).map(\.memberIndices)
        let row = HStack(spacing: ThawBarPieces.gap) {
            ForEach(ThawBarPieces.ranges(count: items.count, groups: groups), id: \.lowerBound) { range in
                glass {
                    HStack(spacing: itemGap) {
                        ForEach(items[range], id: \.tag) { item in tile(for: item, image: images[item.tag]) }
                    }
                    .frame(height: barHeight)
                }
            }
        }
        return ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal, showsIndicators: false) { row }
        }
    }

    /// The bar's look around content: its backdrop, ink, corners, border and shadow.
    func glass(@ViewBuilder _ content: () -> some View) -> some View {
        let appearance = appState.appearanceManager.configuration.resolvedThawBarAppearance
        let screen = previewScreen
        let sample = screen.flatMap { appState.menuBarManager.averageColors[$0.displayID] }
        let clipShape = ThawBarBorderShape.thawBarClip(
            height: cornerHeight,
            roundness: appearance.cornerRoundness
        )

        return content()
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
    }

    func itemList(_ items: [MenuBarItem], images: [MenuBarItemTag: NSImage]) -> some View {
        let metrics = ThawBarListMetrics(scale: itemSizing.scale)
        let pictureWidth = { (item: MenuBarItem) in images[item.tag].map { itemSizing.scaledGlyphSize($0.size).width } ?? 0 }
        let columns = ThawBarListColumns(rows: items.map { (name(of: $0), pictureWidth($0)) }, metrics: metrics)
        return VStack(spacing: itemGap) {
            ForEach(items, id: \.tag) { item in
                ThawBarListRow(
                    name: name(of: item),
                    columns: columns,
                    metrics: metrics,
                    height: metrics.rowHeight(fitting: glyphRowHeight),
                    pictureWidth: pictureWidth(item),
                    appIcon: OverflowFallbackIcon.appIcon(besideReadingOf: item)
                ) {
                    icon(for: images[item.tag])
                } badge: {
                    EmptyView()
                }
            }
        }
    }

    func name(of item: MenuBarItem) -> String {
        GroupFolders.label(for: item.tag) ?? MenuBarItemDisplayName.displayName(for: item)
    }
}
