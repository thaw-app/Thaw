//
//  ThawBarContentView+Pieces.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// The bar in separate pieces, and as a list of rows.
extension ThawBarContentView {
    /// Messages are always in one piece.
    func isInPieces(_ items: [MenuBarItem]) -> Bool {
        layout == .split && !items.isEmpty && source.hasFoundItems && source.canShowPictures
    }

    func pieces(_ items: [MenuBarItem], images: [MenuBarItemTag: MenuBarItemDisplayImage]) -> some View {
        let ranges = ThawBarPieces.ranges(count: items.count, groups: source.groups(in: items.map(ThawBarEntry.init)))
        return HStack(spacing: ThawBarPieces.gap) {
            ForEach(ranges, id: \.lowerBound) { range in
                glass {
                    HStack(spacing: itemSpacing) {
                        ForEach(Array(items.enumerated())[range], id: \.element.uniqueIdentifier) { index, item in
                            itemView(for: item, image: images[item.tag], at: index)
                        }
                    }
                    // Each piece has its own backdrop, which would cover one highlight behind them all.
                    .modifier(highlight(among: items))
                    .frame(height: barHeight)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.vertical, verticalPadding)
                }
            }
        }
    }

    func list(_ items: [MenuBarItem], images: [MenuBarItemTag: MenuBarItemDisplayImage]) -> some View {
        let columns = listColumns(items, images: images)
        return VStack(spacing: itemSpacing) {
            ForEach(Array(items.enumerated()), id: \.element.uniqueIdentifier) { index, item in
                itemView(for: item, image: images[item.tag], at: index, listColumns: columns)
            }
        }
        .modifier(highlight(among: items))
    }

    var listMetrics: ThawBarListMetrics {
        ThawBarListMetrics(scale: itemSizing.scale)
    }

    func listColumns(_ items: [MenuBarItem], images: [MenuBarItemTag: MenuBarItemDisplayImage]) -> ThawBarListColumns {
        ThawBarListColumns(
            rows: items.compactMap { item in
                images[item.tag].map { (source.name(for: ThawBarEntry(item: item)), itemSizing.glyphSize(for: $0).width) }
            },
            metrics: listMetrics
        )
    }
}

/// What an item needs to draw itself as a row of the list.
struct ThawBarItemListStyle {
    let columns: ThawBarListColumns
    let metrics: ThawBarListMetrics
    let height: CGFloat
}
