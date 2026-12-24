//
//  ThawBarCommandPressTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import ThawBar

/// A Command-press clicks until it passes the click threshold, then arranges.
@Suite("Thaw Bar Command-press")
struct ThawBarCommandPressTests {
    @Test("A Command-press released in place clicks")
    func clickInPlace() {
        var press = ThawBarCommandPress()
        press.began(at: CGPoint(x: 10, y: 10))
        let arranging = press.dragged(to: CGPoint(x: 12, y: 11))
        let release = press.ended(hasTarget: false, overSelf: true)
        #expect(!arranging)
        #expect(release == .click)
        #expect(!press.isActive)
    }

    @Test("Past the click threshold it arranges, dropping on another item")
    func dragArranges() {
        var press = ThawBarCommandPress()
        press.began(at: CGPoint(x: 10, y: 10))
        let arranging = press.dragged(to: CGPoint(x: 10 + ThawBarItemPress.dragDistance, y: 10))
        #expect(arranging)
        #expect(press.isArranging)
        let release = press.ended(hasTarget: true, overSelf: false)
        #expect(release == .arrange)
        #expect(!press.isArranging)
    }

    @Test("An arranging drag let go on no other item clicks only back over its own item")
    func dragWithoutTarget() {
        var away = ThawBarCommandPress()
        away.began(at: .zero)
        _ = away.dragged(to: CGPoint(x: 40, y: 0))
        let awayRelease = away.ended(hasTarget: false, overSelf: false)
        #expect(awayRelease == .ignored)

        var back = ThawBarCommandPress()
        back.began(at: .zero)
        _ = back.dragged(to: CGPoint(x: 40, y: 0))
        let backRelease = back.ended(hasTarget: false, overSelf: true)
        #expect(backRelease == .click)
    }

    @Test("A release with no press does nothing")
    func releaseWithoutPress() {
        var press = ThawBarCommandPress()
        let release = press.ended(hasTarget: true, overSelf: true)
        #expect(release == .ignored)
    }

    @Test("A release lands after the item on its trailing half, or on its lower half in a column")
    func afterTheItem() {
        let bounds = CGRect(x: 0, y: 0, width: 40, height: 20)
        func isAfter(_ x: CGFloat, _ y: CGFloat, column: Bool, flipped: Bool = false) -> Bool {
            ThawBarCommandPress.isAfter(CGPoint(x: x, y: y), in: bounds, column: column, flipped: flipped)
        }
        #expect(isAfter(30, 2, column: false))
        #expect(!isAfter(10, 2, column: false))
        #expect(isAfter(10, 2, column: true))
        #expect(!isAfter(10, 18, column: true))
        #expect(isAfter(10, 18, column: true, flipped: true))
    }
}
