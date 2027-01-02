//
//  LayoutDragLift.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Draws a Layout tile lifted off its bar while it is dragged.
enum LayoutDragLift {
    /// Room around the picture for its shadow.
    static let reach: CGFloat = 12

    /// The picture at size with a shadow under it, in an image larger by reach on every side.
    static func lifted(_ image: NSImage, size: CGSize) -> NSImage {
        let canvas = CGRect(origin: .zero, size: size).insetBy(dx: -reach, dy: -reach).size
        return NSImage(size: canvas, flipped: false) { _ in
            let shadow = NSShadow()
            shadow.shadowColor = .black.withAlphaComponent(0.35)
            shadow.shadowBlurRadius = 8
            shadow.shadowOffset = CGSize(width: 0, height: -3)
            shadow.set()
            image.draw(in: CGRect(origin: CGPoint(x: reach, y: reach), size: size))
            return true
        }
    }
}

extension NSDraggingItem {
    /// Sets the picture that follows the pointer, lifted, so that it starts exactly over the tile it came from.
    func setLiftedFrame(_ frame: CGRect, image: NSImage?) {
        guard let image else {
            setDraggingFrame(frame, contents: nil)
            return
        }
        let reach = LayoutDragLift.reach
        setDraggingFrame(frame.insetBy(dx: -reach, dy: -reach), contents: LayoutDragLift.lifted(image, size: frame.size))
    }
}
