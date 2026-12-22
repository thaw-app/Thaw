//
//  ThawIconMotionPlan.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation

/// How the Thaw icon turns from one of its images into the other, worked out from plain values.
///
/// The icon draws in a little, cross-fades while it is smallest and settles back at full size, so the
/// change reads as one object taking a breath. Every frame is the size of the final image, so the
/// item's width changes once, at the first frame, as it does without the motion.
nonisolated enum ThawIconMotionPlan {
    /// Frames from the first to the final image, the final image included.
    static let frameCount = 6
    /// From the first frame to the final image.
    static let duration: TimeInterval = 0.2
    /// How far the icon draws in at the middle of the change, as a fraction of its size.
    static let breathDepth: CGFloat = 0.14

    static var interval: TimeInterval {
        duration / Double(frameCount - 1)
    }

    struct Frame: Equatable {
        /// How much of the new image shows, from 0 to 1. The old image shows the rest.
        let blend: Double
        /// The size both images draw at, as a fraction of their own.
        let scale: CGFloat
    }

    /// The frame at index, from 1 to frameCount; the last is the new image alone at full size. The curves
    /// mirror each other, so frame k of one direction looks like frame frameCount - k of the other.
    static func frame(_ index: Int) -> Frame {
        let progress = Double(min(max(index, 0), frameCount)) / Double(frameCount)
        return Frame(
            blend: progress * progress * (3 - 2 * progress),
            scale: 1 - breathDepth * CGFloat(4 * progress * (1 - progress))
        )
    }

    /// The frame to show after shown, elapsed seconds after first went up. Frames the main thread
    /// was too busy to show in time are skipped, so a change never runs long.
    static func dueFrame(after shown: Int, startedAt first: Int, elapsed: TimeInterval) -> Int {
        let due = first + Int((max(elapsed, 0) / interval).rounded(.down))
        return min(max(shown + 1, due), frameCount)
    }

    /// Where an image of size draws in a frame of canvas size: centred at scale, after shrinking to
    /// fit when it is larger than the canvas.
    static func drawRect(for size: CGSize, in canvas: CGSize, scale: CGFloat) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        let fit = min(1, canvas.width / size.width, canvas.height / size.height) * scale
        let drawn = CGSize(width: size.width * fit, height: size.height * fit)
        return CGRect(origin: CGPoint(x: (canvas.width - drawn.width) / 2, y: (canvas.height - drawn.height) / 2), size: drawn)
    }

    // MARK: Steps

    /// What the icon shows: one state of one icon, and the frame on screen while it changes into it.
    struct Showing<Icon: Equatable & Sendable>: Equatable, Sendable {
        let icon: Icon
        let isRevealed: Bool
        /// Nil once the final image is up.
        var frame: Int?
    }

    enum Step: Equatable {
        /// Put the final image up now, ending any change in progress.
        case finish
        /// Leave the change in progress to run on; it already heads for this state.
        case carryOn
        /// Change from the image shown before, starting at this frame.
        case play(from: Int)
    }

    /// What putting up the image for a state of icon does. Only a new state of the same icon plays. A
    /// change that turns back one in progress starts at the frame that looks like the one on screen.
    static func step<Icon>(showing: Showing<Icon>?, icon: Icon, isRevealed: Bool, isAllowed: Bool) -> Step {
        guard isAllowed, let showing, showing.icon == icon else { return .finish }
        guard showing.isRevealed != isRevealed else { return showing.frame == nil ? .finish : .carryOn }
        return .play(from: showing.frame.map { frameCount - $0 + 1 } ?? 1)
    }
}
