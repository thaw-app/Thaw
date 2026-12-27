//
//  CardHover.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Decides which card's panel is open from where the pointer rests. It says when it wants to be asked again.
struct CardHover {
    /// Long enough that passing over the menu bar opens nothing.
    static let openDelay = Duration.milliseconds(400)
    /// Long enough to cross the gap between an item and its panel.
    static let leaveDelay = Duration.milliseconds(250)

    private(set) var shown: Card?
    private(set) var deadline: ContinuousClock.Instant?
    private var item: Card?
    private var isOverPanel = false
    /// The item that was clicked. Its menu is what was wanted, so the panel waits until the pointer has been away.
    private var clicked: Card?
    /// What shows once the deadline has passed.
    private var aim: Card?

    mutating func enter(_ card: Card, now: ContinuousClock.Instant) {
        item = card
        retarget(now)
    }

    /// The next item may be entered before the last one is left.
    mutating func leave(_ card: Card, now: ContinuousClock.Instant) {
        if item == card {
            item = nil
        }
        if clicked == card {
            clicked = nil
        }
        retarget(now)
    }

    mutating func setOverPanel(_ isOver: Bool, now: ContinuousClock.Instant) {
        isOverPanel = isOver && shown != nil
        retarget(now)
    }

    mutating func click(_ card: Card) {
        self = CardHover()
        item = card
        clicked = card
    }

    mutating func advance(now: ContinuousClock.Instant) {
        guard let deadline, now >= deadline else { return }
        self.deadline = nil
        shown = aim
        isOverPanel = false
    }

    private mutating func retarget(_ now: ContinuousClock.Instant) {
        let target = isOverPanel ? shown : item == clicked ? nil : item
        guard target != aim else { return }
        aim = target
        deadline = target == shown ? nil : now + (shown == nil ? Self.openDelay : Self.leaveDelay)
    }
}
