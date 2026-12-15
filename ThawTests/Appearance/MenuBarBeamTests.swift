//
//  MenuBarBeamTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

@MainActor
@Suite("The look's beam")
struct MenuBarBeamTests {
    @Test("A look saved without a beam, or with a set this version doesn't know, opens with none", arguments: [nil, "aurora"])
    func missingOrUnknownBeamIsOff(stored: String?) throws {
        var look = MenuBarAppearancePartialConfiguration.defaultConfiguration
        look.beam = .sunset
        look.hasBorder = true
        let data = try JSONEncoder().encode(look)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["beam"] = stored
        let decoded = try JSONDecoder().decode(MenuBarAppearancePartialConfiguration.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.beam == .off)
        #expect(decoded.hasBorder, "the rest of the look still loads")
    }

    @Test("Light and Dark looks and the Thaw Bar's own look each keep their beam")
    func beamRoundTrips() throws {
        var configuration = MenuBarAppearanceConfigurationV2.defaultConfiguration
        configuration.isDynamic = true
        configuration.lightModeConfiguration.beam = .ocean
        configuration.darkModeConfiguration.beam = .sunset
        configuration.thawBarAppearance.overridesMenuBar = true
        configuration.thawBarAppearance.beam = .mono
        let data = try JSONEncoder().encode(configuration)
        #expect(try JSONDecoder().decode(MenuBarAppearanceConfigurationV2.self, from: data) == configuration)
    }

    @Test("The Thaw Bar has no beam when the menu bar look has no shape to run it along")
    func thawBarBeamNeedsAShape() {
        var configuration = MenuBarAppearanceConfigurationV2.defaultConfiguration
        configuration.isDynamic = false
        configuration.staticConfiguration.beam = .colorful
        configuration.shapeKind = .full
        #expect(configuration.resolvedThawBarAppearance.beam == .colorful)
        configuration.shapeKind = .noShape
        #expect(configuration.resolvedThawBarAppearance.beam == .off)
    }

    nonisolated struct RuleCase: Sendable, CustomTestStringConvertible {
        let shapeKind: MenuBarShapeKind
        let revealed: MenuBarSectionName?
        var byThaw = false
        let shows: Bool

        var testDescription: String {
            "\(shapeKind) with \(revealed.map(\.rawValue) ?? "nothing") revealed\(byThaw ? " by Thaw" : ""): \(shows ? "shows" : "off")"
        }
    }

    @Test("The menu bar runs the beam along a shape only while a person has hidden items showing", arguments: [
        RuleCase(shapeKind: .full, revealed: .hidden, shows: true),
        RuleCase(shapeKind: .split, revealed: .alwaysHidden, shows: true),
        RuleCase(shapeKind: .notch, revealed: .hidden, shows: true),
        RuleCase(shapeKind: .full, revealed: nil, shows: false),
        RuleCase(shapeKind: .full, revealed: .visible, shows: false),
        RuleCase(shapeKind: .noShape, revealed: .hidden, shows: false),
        // Always show hidden items, and the reveal Zen mode gives back.
        RuleCase(shapeKind: .full, revealed: .hidden, byThaw: true, shows: false),
        RuleCase(shapeKind: .notch, revealed: .alwaysHidden, byThaw: true, shows: false),
    ])
    func menuBarRule(ruleCase: RuleCase) {
        let shown = MenuBarBeamRule.beam(.ocean, shapeKind: ruleCase.shapeKind, revealedSection: ruleCase.revealed, revealIsPolicy: ruleCase.byThaw)
        #expect(shown == (ruleCase.shows ? .ocean : .off))
    }

    @Test("The search field takes the look's beam, and none without a shape", arguments: [MenuBarShapeKind.full, .split, .notch, .noShape])
    func searchFieldRule(shapeKind: MenuBarShapeKind) {
        #expect(MenuBarBeamRule.searchFieldBeam(.sunset, shapeKind: shapeKind) == (shapeKind == .noShape ? .off : .sunset))
    }

    @Test("Each piece of a split shape gets its own beam, placed from the top left")
    func piecesOfASplitShape() throws {
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 40)
        let shape = CGMutablePath()
        shape.addRoundedRect(in: CGRect(x: 600, y: 5, width: 200, height: 20), cornerWidth: 10, cornerHeight: 10)
        shape.addRoundedRect(in: CGRect(x: 10, y: 5, width: 100, height: 20), cornerWidth: 10, cornerHeight: 10)

        func rounded(_ rect: CGRect) -> [CGFloat] {
            [rect.minX, rect.minY, rect.width, rect.height].map { ($0 * 100).rounded() / 100 }
        }
        let pieces = MenuBarBeamRule.pieces(of: shape, in: bounds).sorted { $0.frame.minX < $1.frame.minX }
        #expect(pieces.map { rounded($0.frame) } == [[10, 15, 100, 20], [600, 15, 200, 20]])
        let outline = try #require(pieces.first?.outline)
        #expect(rounded(outline.path(in: .zero).boundingRect) == [0, 0, 100, 20])
        #expect(MenuBarBeamRule.pieces(of: nil, in: bounds).isEmpty)
    }

    @Test("The overlay holds the beam's view only while it shows, above the glass added after it")
    func overlayHoldsTheBeamOnlyWhileItShows() throws {
        let container = NSView(frame: CGRect(x: 0, y: 0, width: 1000, height: 40))
        let beam = MenuBarBeamOverlay(container: container)
        let shape = CGPath(roundedRect: CGRect(x: 10, y: 5, width: 300, height: 20), cornerWidth: 10, cornerHeight: 10, transform: nil)
        beam.show(.colorful, shapeKind: .full, revealedSection: .hidden, revealIsPolicy: false, along: shape)
        let host = try #require(container.subviews.last)

        container.addSubview(NSView())
        beam.show(.colorful, shapeKind: .full, revealedSection: .hidden, revealIsPolicy: false, along: shape)
        #expect(container.subviews.last === host)
        beam.show(.colorful, shapeKind: .full, revealedSection: nil, revealIsPolicy: false, along: shape)
        #expect(host.superview == nil, "nothing is left turning once hidden items hide")
    }

    @Test("A piece's outline insets evenly, so the hairline sits just inside the edge")
    func outlineInsets() {
        let outline = MenuBarBeamOutline(path: Path(CGRect(x: 0, y: 0, width: 100, height: 20)))
        let inset = outline.inset(by: 0.75).path(in: .zero).boundingRect
        #expect(abs(inset.minX - 0.75) < 0.01 && abs(inset.maxX - 99.25) < 0.01)
        #expect(abs(inset.minY - 0.75) < 0.01 && abs(inset.maxY - 19.25) < 0.01)
    }

    @Test("Each beam set has its own label")
    func labels() {
        let labels = Set(SearchFieldBeam.allCases.map { String(localized: $0.localized) })
        #expect(labels.count == SearchFieldBeam.allCases.count)
    }
}
