//
//  ThawBarListRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The sizes of the list arrangement's rows, which follow the item size.
public nonisolated struct ThawBarListMetrics: Equatable, Sendable {
    /// A picture is as tall as the menu bar, mostly empty above and below, so a row is shorter than one.
    private static let rowHeight: CGFloat = 30
    /// Pictures wider than this are readings, such as a clock or a percentage, not icons.
    private static let widestIcon: CGFloat = 46
    private static let narrowestIconColumn: CGFloat = 28
    private static let appIconLength: CGFloat = 18

    public let fontSize: CGFloat
    private let scale: CGFloat

    public init(scale: CGFloat) {
        self.scale = scale
        fontSize = (13 * scale).clamped(to: 10 ... 22)
    }

    public func rowHeight(fitting glyphRowHeight: CGFloat) -> CGFloat {
        min(glyphRowHeight, (Self.rowHeight * scale).rounded())
    }

    public func isReading(width: CGFloat) -> Bool {
        width > Self.widestIcon * scale
    }

    var appIconLength: CGFloat {
        (Self.appIconLength * scale).rounded()
    }

    var narrowestIconColumn: CGFloat {
        (Self.narrowestIconColumn * scale).rounded()
    }

    /// A longer name is cut off at the end.
    func width(of name: String) -> CGFloat {
        let text = NSAttributedString(string: name, attributes: [.font: NSFont.systemFont(ofSize: fontSize)]).size().width
        return min((text + 1).rounded(.up), (fontSize * 16).rounded())
    }
}

/// The widths the list's rows share, so icons, names and readings line up.
public nonisolated struct ThawBarListColumns: Equatable, Sendable {
    static let sidePadding = ThawSpacing.compact
    static let gap = ThawSpacing.base

    public let icon: CGFloat
    public let name: CGFloat
    /// 0 when no item has a reading.
    public let reading: CGFloat

    public init(rows: [(name: String, pictureWidth: CGFloat)], metrics: ThawBarListMetrics) {
        let widths = rows.map(\.pictureWidth)
        icon = widths.filter { !metrics.isReading(width: $0) }.max().map { max($0, metrics.narrowestIconColumn) } ?? metrics.narrowestIconColumn
        name = rows.map { metrics.width(of: $0.name) }.max() ?? 0
        reading = widths.filter { metrics.isReading(width: $0) }.max() ?? 0
    }
}

/// One row of the list: the item's icon, its name, and its picture at the end when that is a reading.
public struct ThawBarListRow<Picture: View, Badge: View>: View {
    private let name: String
    private let columns: ThawBarListColumns
    private let metrics: ThawBarListMetrics
    private let height: CGFloat
    private let isReading: Bool
    private let appIcon: NSImage?
    private let picture: Picture
    private let badge: Badge

    /// appIcon stands at the start of a row whose picture is a reading; nil leaves that place empty.
    public init(
        name: String,
        columns: ThawBarListColumns,
        metrics: ThawBarListMetrics,
        height: CGFloat,
        pictureWidth: CGFloat,
        appIcon: NSImage?,
        @ViewBuilder picture: () -> Picture,
        @ViewBuilder badge: () -> Badge
    ) {
        self.name = name
        self.columns = columns
        self.metrics = metrics
        self.height = height
        isReading = metrics.isReading(width: pictureWidth)
        self.appIcon = appIcon
        self.picture = picture()
        self.badge = badge()
    }

    public var body: some View {
        HStack(spacing: ThawBarListColumns.gap) {
            icon
                .frame(width: columns.icon, height: height)
                .overlay(alignment: .topTrailing) { badge }
            Text(verbatim: name)
                .font(.system(size: metrics.fontSize))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: columns.name, alignment: .leading)
                // The item already reads its name.
                .accessibilityHidden(true)
            if columns.reading > 0 {
                ZStack {
                    if isReading { picture }
                }
                .frame(width: columns.reading, height: height, alignment: .trailing)
            }
        }
        .padding(.horizontal, ThawBarListColumns.sidePadding)
        .frame(height: height)
    }

    @ViewBuilder
    private var icon: some View {
        if !isReading {
            picture
        } else if let appIcon {
            Image(nsImage: appIcon)
                .resizable()
                .interpolation(.high)
                .frame(width: metrics.appIconLength, height: metrics.appIconLength)
                .accessibilityHidden(true)
        }
    }
}
