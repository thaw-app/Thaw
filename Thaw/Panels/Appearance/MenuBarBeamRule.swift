//
//  MenuBarBeamRule.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import SwiftUI
import ThawUI

/// When the menu bar shows the look's beam, and the pieces of the shape it runs along.
nonisolated enum MenuBarBeamRule {
    /// The beam the menu bar draws: the look's own while a person has hidden items showing in the bar, and only
    /// along a shape. A reveal Thaw keeps up by itself, such as Always show hidden items, has none, so the beam
    /// never runs nonstop; nothing turns on the bar between reveals either.
    static func beam(_ beam: SearchFieldBeam, shapeKind: MenuBarShapeKind, revealedSection: MenuBarSectionName?, revealIsPolicy: Bool) -> SearchFieldBeam {
        guard shapeKind != .noShape, !revealIsPolicy, revealedSection == .hidden || revealedSection == .alwaysHidden else { return .off }
        return beam
    }

    /// The search field's beam: the look's own while the panel is open, and none without a shape, as on the
    /// Thaw Bar.
    static func searchFieldBeam(_ beam: SearchFieldBeam, shapeKind: MenuBarShapeKind) -> SearchFieldBeam {
        shapeKind == .noShape ? .off : beam
    }

    /// Each separate piece of shape, such as the two pills of a split shape or the two sides of the notch, in its
    /// own frame. Frames are measured from the top left of bounds, as SwiftUI lays them out.
    static func pieces(of shape: CGPath?, in bounds: CGRect) -> [MenuBarBeamPiece] {
        guard let shape else { return [] }
        return shape.componentsSeparated().compactMap { component in
            let box = component.boundingBoxOfPath
            guard box.width >= 1, box.height >= 1 else { return nil }
            // AppKit's y runs up and SwiftUI's down, so each piece is turned over into its own frame.
            var turnOver = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -box.minX, ty: box.maxY)
            guard let local = component.copy(using: &turnOver) else { return nil }
            return MenuBarBeamPiece(
                frame: CGRect(x: box.minX - bounds.minX, y: bounds.maxY - box.maxY, width: box.width, height: box.height),
                outline: MenuBarBeamOutline(path: Path(local))
            )
        }
    }
}

/// One piece of the menu bar's shape: where it sits, and its outline in its own frame.
nonisolated struct MenuBarBeamPiece: Equatable {
    var frame: CGRect
    var outline: MenuBarBeamOutline
}

/// A piece's outline, which the beam insets to draw its hairline just inside the edge.
nonisolated struct MenuBarBeamOutline: InsettableShape, Equatable {
    /// Already in the frame the beam draws in, so path(in:) ignores the rectangle it is given.
    var path: Path
    var inset: CGFloat = 0

    func path(in _: CGRect) -> Path {
        guard inset > 0 else { return path }
        let edge = path.cgPath.copy(strokingWithWidth: inset * 2, lineCap: .butt, lineJoin: .round, miterLimit: 10)
        return Path(path.cgPath.subtracting(edge))
    }

    func inset(by amount: CGFloat) -> MenuBarBeamOutline {
        var outline = self
        outline.inset += amount
        return outline
    }
}
