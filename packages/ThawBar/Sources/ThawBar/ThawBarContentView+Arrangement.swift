//
//  ThawBarContentView+Arrangement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// The items laid out in the bar's arrangement.
extension ThawBarContentView {
    /// Reuse resolved images for grid column widths instead of resolving twice.
    private func columnWidths(
        items: [MenuBarItem],
        using images: [MenuBarItemTag: MenuBarItemDisplayImage]
    ) -> [CGFloat] {
        guard let maxHeight = itemMaxHeight, maxHeight > 0 else { return [] }
        let rows = items.thawBarRows(of: gridColumns)
        return (0 ..< gridColumns).map { col in
            rows.compactMap { row in
                guard let item = row.dropFirst(col).first, let image = images[item.tag] else { return nil }
                return itemWidth(item, image: image)
            }.max() ?? 0
        }
    }

    func arrangedItems(_ items: [MenuBarItem]) -> some View {
        let images = resolvedImages(items: items)
        return ScrollViewReader { proxy in
            Group {
                switch layout {
                case .horizontal:
                    ScrollView(.horizontal) {
                        HStack(spacing: itemSpacing) {
                            ForEach(Array(items.enumerated()), id: \.element.uniqueIdentifier) { index, item in
                                itemView(for: item, image: images[item.tag], at: index)
                            }
                        }
                        .modifier(highlight(among: items))
                        .frame(height: barHeight)
                    }
                    .environment(\.isScrollEnabled, frame.width == screen.frame.width)
                    .defaultScrollAnchor(.trailing)

                case .vertical:
                    ScrollView(.vertical) {
                        VStack(spacing: itemSpacing) {
                            ForEach(Array(items.enumerated()), id: \.element.uniqueIdentifier) { index, item in
                                itemView(for: item, image: images[item.tag], at: index)
                            }
                        }
                        .modifier(highlight(among: items))
                    }

                case .grid:
                    grid(items, images: images)

                case .split:
                    ScrollView(.horizontal) { pieces(items, images: images) }
                        .environment(\.isScrollEnabled, frame.width == screen.frame.width)
                        .defaultScrollAnchor(.trailing)

                case .list:
                    ScrollView(.vertical) { list(items, images: images) }
                }
            }
            .onChange(of: keyboardFocus.scrollRequest, initial: true) {
                guard let index = keyboardFocus.index, items.indices.contains(index) else { return }
                withThawAnimation(ThawMotion.quick) {
                    proxy.scrollTo(items[index].uniqueIdentifier)
                }
            }
        }
        .scrollIndicatorsFlash(trigger: scrollIndicatorsFlashTrigger)
        .task {
            scrollIndicatorsFlashTrigger += 1
        }
    }

    private func grid(_ items: [MenuBarItem], images: [MenuBarItemTag: MenuBarItemDisplayImage]) -> some View {
        let columnWidths = self.columnWidths(items: items, using: images)
        return ScrollView(.vertical) {
            VStack(spacing: 0) {
                let rows = items.thawBarRows(of: gridColumns)
                ForEach(Array(rows.enumerated()), id: \.element.first?.uniqueIdentifier) { rowIndex, rowItems in
                    HStack(spacing: itemSpacing) {
                        ForEach(Array(rowItems.enumerated()), id: \.element.uniqueIdentifier) { colIndex, item in
                            if rows.count > 1 {
                                itemView(for: item, image: images[item.tag], at: rowIndex * gridColumns + colIndex)
                                    .frame(width: columnWidths[colIndex], alignment: .center)
                            } else {
                                itemView(for: item, image: images[item.tag], at: rowIndex * gridColumns + colIndex)
                            }
                        }
                        // Pad partial rows only in multi-row grids to align with the columns above.
                        if rows.count > 1, rowItems.count < gridColumns {
                            ForEach(rowItems.count ..< gridColumns, id: \.self) { colIndex in
                                Color.clear
                                    .frame(width: columnWidths[colIndex], height: itemRowHeight)
                            }
                        }
                    }
                    .frame(height: itemRowHeight)
                }
            }
            .modifier(highlight(among: items))
        }
    }
}

extension Array {
    /// Runs of count elements in order, the last one shorter when they don't divide evenly: a grid's rows.
    func thawBarRows(of count: Int) -> [ArraySlice<Element>] {
        stride(from: 0, to: self.count, by: count).map { self[$0 ..< Swift.min($0 + count, self.count)] }
    }
}
