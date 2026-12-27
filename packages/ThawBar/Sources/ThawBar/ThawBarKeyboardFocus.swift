//
//  ThawBarKeyboardFocus.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Observation

/// Which Thaw Bar item the keyboard has highlighted, when a shortcut
/// opened the bar or VoiceOver is running.
///
/// The panel takes key focus only then, so the arrow keys move this
/// highlight instead of reaching the frontmost app, and Return or Space
/// clicks the highlighted item. A click open without VoiceOver never takes
/// focus, and index stays nil.
@MainActor
@Observable
final class ThawBarKeyboardFocus {
    /// How the arrow keys map onto the layout.
    enum Arrangement: Equatable {
        /// One row: left and right move; up and down do nothing.
        case row
        /// One column: every arrow moves one item.
        case column
        /// Rows of this many items: left and right move one, up and down one row.
        case grid(columns: Int)
    }

    /// The highlighted item's position among the bar's items.
    private(set) var index: Int?

    /// Bumped when Return or Space asks the highlighted item to click.
    private(set) var activationRequest = 0

    /// Bumped when the keyboard moves the highlight, so the bar scrolls to it. The pointer's own moves
    /// don't count: the item is already under it.
    private(set) var scrollRequest = 0

    private var itemCount = 0
    private var arrangement = Arrangement.row
    /// Apart from index, which is also nil while a bar opened by the keyboard has no items yet.
    private var isInUse = false
    /// The highlight stays on it until the bar lists it in its new place.
    private var followedID: String?
    /// Runs when items arrive after begin found none, so the panel can announce the first one.
    @ObservationIgnored var onLateHighlight: () -> Void = { /* Nothing until the panel sets it. */ }

    /// Starts keyboard use: highlights the first item.
    func begin() {
        isInUse = true
        index = itemCount > 0 ? 0 : nil
        scrollRequest += 1
    }

    /// Ends keyboard use.
    func end() {
        isInUse = false
        followedID = nil
        index = nil
    }

    /// Keeps the highlight inside the current items after they change.
    func update(itemCount: Int, arrangement: Arrangement) {
        self.itemCount = itemCount
        self.arrangement = arrangement
        guard isInUse else { return }
        let wasEmpty = index == nil
        self.index = itemCount > 0 ? min(index ?? 0, itemCount - 1) : nil
        if wasEmpty, self.index != nil {
            scrollRequest += 1
            onLateHighlight()
        }
    }

    /// Moves the highlight. dx is -1 or 1 for left and right, dy for up
    /// and down. A grid keeps the column: up and down stop where the next row has no item in it.
    func move(dx: Int, dy: Int) {
        guard itemCount > 0, let index else { return }
        followedID = nil
        let next = neighbor(of: index, dx: dx, dy: dy)
        guard next != index else { return }
        self.index = next
        scrollRequest += 1
    }

    /// Index itself where there is no item.
    func neighbor(of index: Int, dx: Int, dy: Int) -> Int {
        let step = switch arrangement {
        case .row: dx
        case .column: dx + dy
        case let .grid(columns): dx + dy * max(1, columns)
        }
        let target = index + step
        return target >= 0 && target < itemCount ? target : index
    }

    /// Standard hiding lists a moved item in its new place only later.
    func follow(_ id: String, among ids: [String]) {
        guard isInUse else { return }
        followedID = id
        itemsDidChange(ids)
    }

    func itemsDidChange(_ ids: [String]) {
        guard isInUse, let followedID, let place = ids.firstIndex(of: followedID), place != index else { return }
        index = place
        scrollRequest += 1
    }

    /// The pointer moved onto an item: the highlight follows it, so only one
    /// item is ever marked and the arrow keys carry on from where the pointer
    /// is. Does nothing while the keyboard is not in use.
    func pointerEntered(_ newIndex: Int) {
        guard index != nil, newIndex >= 0, newIndex < itemCount else { return }
        followedID = nil
        index = newIndex
    }

    /// Asks the highlighted item to click.
    func activate() {
        guard index != nil else { return }
        activationRequest += 1
    }
}
