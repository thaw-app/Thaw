//
//  ThawBarPanel+Arranging.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

nonisolated enum ThawBarMove: CaseIterable {
    case left, right, up, down

    init?(keyCode: UInt16) {
        switch keyCode {
        case 123: self = .left
        case 124: self = .right
        case 125: self = .down
        case 126: self = .up
        default: return nil
        }
    }

    var dx: Int {
        switch self {
        case .left: -1
        case .right: 1
        case .up, .down: 0
        }
    }

    var dy: Int {
        switch self {
        case .up: -1
        case .down: 1
        case .left, .right: 0
        }
    }

    /// Along the row, or along the column.
    static func actions(in layout: ThawBarLayout) -> [Self] {
        layout == .vertical || layout == .list ? [.up, .down] : [.left, .right]
    }

    var actionName: LocalizedStringKey {
        switch self {
        case .left: "Move left"
        case .right: "Move right"
        case .up: "Move up"
        case .down: "Move down"
        }
    }

    func announcement(for name: String) -> String {
        switch self {
        case .left: String(localized: "Moved \(name) left")
        case .right: String(localized: "Moved \(name) right")
        case .up: String(localized: "Moved \(name) up")
        case .down: String(localized: "Moved \(name) down")
        }
    }
}

extension ThawBarSource {
    /// Nil when the move was not taken.
    func reorder(from index: Int, to target: Int, on display: CGDirectDisplayID) -> ThawBarEntry? {
        let entries = entries(on: display)
        guard canReorder, index != target, entries.indices.contains(index), entries.indices.contains(target),
              reorder(entries[index], nextTo: entries[target], after: target > index)
        else { return nil }
        return entries[index]
    }
}

extension ThawBarPanel {
    /// The keys Layout's bars use. Command-Option works too, for a Mac where another app has Option with the arrow keys.
    func handleItemKey(_ event: NSEvent) -> Bool {
        switch event.modifierFlags.intersection([.command, .option, .control, .shift]) {
        case .option, [.command, .option]:
            guard let move = ThawBarMove(keyCode: event.keyCode), (contentView as? ThawBarHostingView)?.source.canReorder == true else { return false }
            if let index = keyboardFocus.index {
                arrange(move, at: index)
            }
            return true
        case .shift where event.keyCode == 109, .control where event.keyCode == 36:
            showHighlightedMenu()
            return true
        default:
            return false
        }
    }

    /// The bar can list other items by the time VoiceOver runs a move.
    func arrange(_ move: ThawBarMove, itemID: String) {
        guard let content = contentView as? ThawBarHostingView,
              let index = content.source.entries(on: content.displayID).firstIndex(where: { $0.id == itemID })
        else { return }
        arrange(move, at: index)
    }

    private func arrange(_ move: ThawBarMove, at index: Int) {
        guard let content = contentView as? ThawBarHostingView else { return }
        let name = content.itemName(at: index) ?? ""
        let target = keyboardFocus.neighbor(of: index, dx: move.dx, dy: move.dy)
        guard let moved = content.source.reorder(from: index, to: target, on: content.displayID) else { return }
        keyboardFocus.follow(moved.id, among: content.source.entries(on: content.displayID).map(\.id))
        showHighlightTooltip()
        if voiceOver.isRunning() {
            voiceOver.announce(move.announcement(for: name))
        }
    }

    /// Reads the highlighted item to VoiceOver, which can't see a highlight that is only drawn.
    func announceHighlight(openingWith barName: String? = nil) {
        showHighlightTooltip()
        guard voiceOver.isRunning() else { return }
        let itemName = keyboardFocus.index.flatMap { (contentView as? ThawBarHostingView)?.itemName(at: $0) }
        let message = [barName, itemName].compactMap(\.self).joined(separator: ". ")
        guard !message.isEmpty else { return }
        voiceOver.announce(message)
    }

    private var highlightedItemView: ThawBarItemClickView.Represented? {
        guard let index = keyboardFocus.index, let content = contentView as? ThawBarHostingView else { return nil }
        let entries = content.source.entries(on: content.displayID)
        guard entries.indices.contains(index) else { return nil }
        return content.clickView(for: entries[index].id)
    }

    private func showHighlightedMenu() {
        guard let view = highlightedItemView, let menu = view.thawMenuProvider?() else { return }
        cancelHighlightTooltip()
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.isFlipped ? view.bounds.maxY : 0), in: view)
    }

    func showHighlightTooltip() {
        cancelHighlightTooltip()
        guard acceptsKeyboard, let host else { return }
        highlightTooltip = Task { [weak self, delay = host.tooltipDelay] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, acceptsKeyboard, isVisible else { return }
            highlightedItemView?.showTooltip()
        }
    }

    func cancelHighlightTooltip() {
        guard highlightTooltip != nil else { return }
        highlightTooltip?.cancel()
        highlightTooltip = nil
        CustomTooltipPanel.shared.dismiss()
    }
}
