//
//  MenuBarBeamOverlay.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// The look's beam on one display's overlay, along each piece of the shape the overlay draws.
///
/// The overlay sits under the menu bar's items, so the beam does too. Its view exists only while
/// MenuBarBeamRule shows a beam: it eases in when added and is taken away when the beam goes off, so nothing
/// is left turning on the bar. Core Animation runs the beam; the overlay's own redraws only replace the view
/// when the beam or the pieces change. The overlay redraws on each reveal, through revealedSectionChanges.
@MainActor
final class MenuBarBeamOverlay {
    private weak var container: NSView?
    private var host: NSHostingView<MenuBarBeamPieces>?

    init(container: NSView) {
        self.container = container
    }

    /// Shows the beam the rule allows for manager's reveal along shape, in the container's coordinates, or
    /// takes it away.
    func show(_ beam: SearchFieldBeam, shapeKind: MenuBarShapeKind, along shape: CGPath?, following manager: MenuBarManager?) {
        let revealedSection = manager?.sectionController.revealedSection
        let revealIsPolicy = manager?.revealAttribution.state.revealIsPolicy ?? false
        show(beam, shapeKind: shapeKind, revealedSection: revealedSection, revealIsPolicy: revealIsPolicy, along: shape)
    }

    func show(_ beam: SearchFieldBeam, shapeKind: MenuBarShapeKind, revealedSection: MenuBarSectionName?, revealIsPolicy: Bool, along shape: CGPath?) {
        guard let container else { return }
        let shown = MenuBarBeamRule.beam(beam, shapeKind: shapeKind, revealedSection: revealedSection, revealIsPolicy: revealIsPolicy)
        let pieces = shown == .off ? [] : MenuBarBeamRule.pieces(of: shape, in: container.bounds)
        guard !pieces.isEmpty else {
            host?.removeFromSuperview()
            host = nil
            return
        }
        let drawing = MenuBarBeamPieces(beam: shown, pieces: pieces)
        let host = host ?? makeHost(drawing)
        if host.rootView != drawing {
            host.rootView = drawing
        }
        host.frame = container.bounds
        // Glass the overlay adds later goes on top of its subviews, so the beam goes back above it.
        if container.subviews.last !== host {
            container.addSubview(host, positioned: .above, relativeTo: nil)
        }
    }

    private func makeHost(_ drawing: MenuBarBeamPieces) -> NSHostingView<MenuBarBeamPieces> {
        let host = NSHostingView(rootView: drawing)
        // The overlay sizes the view; it must not size itself to fit.
        host.sizingOptions = []
        self.host = host
        return host
    }
}

/// A beam along each piece: the glow, and the hairline and glint over it.
struct MenuBarBeamPieces: View, Equatable {
    let beam: SearchFieldBeam
    let pieces: [MenuBarBeamPiece]

    var body: some View {
        ZStack(alignment: .topLeading) {
            // By position, so a piece that changes size keeps its beam rather than easing in again.
            ForEach(pieces.indices, id: \.self) { index in
                let piece = pieces[index]
                ZStack {
                    SearchFieldBeamView(outline: piece.outline, beam: beam, part: .spill)
                    SearchFieldBeamView(outline: piece.outline, beam: beam, part: .edge)
                }
                .frame(width: piece.frame.width, height: piece.frame.height)
                .offset(x: piece.frame.minX, y: piece.frame.minY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
