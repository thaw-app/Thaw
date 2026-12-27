//
//  BarContent.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// What a card draws in the menu bar: a small graphic and a short value.
package struct BarContent: Equatable {
    enum Graphic: Equatable {
        case chart([Int])
        case symbol(String)
        /// The text says it all.
        case none
    }

    static let chartLength = 14
    private static let height: CGFloat = 18
    private static let chartSize = NSSize(width: 26, height: 13)
    private static let gap: CGFloat = 4

    let graphic: Graphic
    let text: String
    /// A second line, with both set small.
    let secondText: String?
    /// What VoiceOver and the item's menu say.
    let description: String

    package init(_ card: Card, _ content: CardContent?) {
        graphic = switch content?.graphic {
        case _ where content?.condition == .offline: .symbol("network.slash")
        case _ where card == .network: .none
        case .gauge where card == .devices: .symbol(content?.symbol ?? card.symbol)
        case let .chart(values): .chart(Array(values.suffix(Self.chartLength)))
        case let .gauge(percent) where card == .battery: .symbol(Self.batterySymbol(percent))
        case .gauge(0) where card == .audio: .symbol("speaker.slash.fill")
        case .status(isProblem: true): .symbol("exclamationmark.triangle.fill")
        case _ where card == .cpu: .chart([])
        default: .symbol(card.symbol)
        }
        text = content?.shortValue ?? "–"
        secondText = card == .network && content?.condition != .offline ? content?.detail ?? "–" : nil
        description = content.map { "\(card.title): \($0.value) \($0.detail)" } ?? card.title
    }

    private static func batterySymbol(_ percent: Int) -> String {
        "battery.\((percent + 12) / 25 * 25)percent"
    }

    /// A template, so the menu bar colors it as it does every other icon.
    @MainActor
    package func image() -> NSImage {
        if let secondText {
            return Self.image(of: [text, secondText])
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.black,
        ]
        let text = NSAttributedString(string: text, attributes: attributes)
        let symbol = symbolImage()
        let graphicWidth = symbol?.size.width ?? Self.chartSize.width
        // A percentage has room for two digits at least, so the item doesn't change width as it passes 10%.
        let minimum = text.string.hasSuffix("%") ? NSAttributedString(string: "88%", attributes: attributes).size().width : 0
        let textWidth = max(text.size().width, minimum)
        let size = NSSize(width: ceil(graphicWidth + Self.gap + textWidth), height: Self.height)
        let image = NSImage(size: size, flipped: false) { rect in
            if let symbol {
                symbol.draw(at: NSPoint(x: 0, y: (rect.height - symbol.size.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
            } else {
                drawChart(in: NSRect(x: 0, y: (rect.height - Self.chartSize.height) / 2, width: Self.chartSize.width, height: Self.chartSize.height))
            }
            text.draw(at: NSPoint(x: graphicWidth + Self.gap, y: (rect.height - text.size().height) / 2))
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Two short lines, with room for three digits so the item keeps its width.
    private static func image(of lines: [String]) -> NSImage {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium),
            .foregroundColor: NSColor.black,
        ]
        let lines = lines.map { NSAttributedString(string: $0, attributes: attributes) }
        let widest = NSAttributedString(string: "↓ 888 MB/s", attributes: attributes).size().width
        let width = ceil(max(widest, lines.map { $0.size().width }.max() ?? 0))
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            let lineHeight = rect.height / CGFloat(lines.count)
            for (index, line) in lines.enumerated() {
                let size = line.size()
                line.draw(at: NSPoint(x: rect.maxX - size.width, y: rect.maxY - lineHeight * CGFloat(index) - (lineHeight + size.height) / 2))
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    @MainActor
    private func symbolImage() -> NSImage? {
        guard case let .symbol(name) = graphic else { return nil }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .medium))
    }

    private func drawChart(in rect: NSRect) {
        NSColor.black.withAlphaComponent(0.2).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).fill()
        guard case let .chart(values) = graphic, !values.isEmpty else { return }
        // The clip is only for the chart, or it would hide the text drawn after it.
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).addClip()
        let step = rect.width / CGFloat(Self.chartLength)
        NSColor.black.setFill()
        for (index, value) in values.reversed().enumerated() {
            let height = max(1, rect.height * CGFloat(value) / 100)
            NSRect(x: rect.maxX - step * CGFloat(index + 1), y: rect.minY, width: step, height: height).fill()
        }
    }
}
