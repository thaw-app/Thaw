//
//  ThawIconMotion.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawConcurrency

/// Turns the Thaw icon from one image into the other when a section is shown or hidden.
///
/// MenuBarAgent draws the button from a snapshot AppKit takes when its image changes, so a layer animation
/// or symbol effect may never reach the bar. The frames are plain images set one after another, each with
/// the final image's size and template flag so the item's width holds still. The change always ends on the
/// final image it was given.
@MainActor
final class ThawIconMotion {
    /// What the motion reads and draws with, so tests can run it without a menu bar.
    struct Environment {
        /// False while the hidden flag or Reduce Motion turns the motion off.
        var isAllowed: @MainActor () -> Bool
        /// One frame between two images, the size of the second.
        var draw: @MainActor (_ from: NSImage, _ to: NSImage, ThawIconMotionPlan.Frame) -> NSImage
        var now: @MainActor () -> Date
        var sleep: @MainActor (Duration) async throws -> Void
    }

    private typealias Plan = ThawIconMotionPlan

    /// What the button shows, and the final image a change in progress ends on.
    private struct Showing {
        var plan: Plan.Showing<Look>
        var image: NSImage?
        weak var button: NSButton?
    }

    /// An icon with or without the badge dot. The dot coming or going puts the image up at once, so
    /// frames are only ever drawn between two images that agree on it.
    private nonisolated struct Look: Hashable {
        let icon: ControlItemImageSet
        let isBadged: Bool
    }

    /// What one change's frames were drawn from. Images of another size or template flag draw them again.
    private struct DrawnKey: Hashable {
        let look: Look
        let isRevealed: Bool
        let fromSize: CGSize
        let toSize: CGSize
        let isTemplate: Bool
    }

    private let environment: Environment
    private var showing: Showing?
    private var drawn: [DrawnKey: [NSImage]] = [:]
    private let playing = TaskSlot()

    init(environment: Environment) {
        self.environment = environment
    }

    /// Puts image on button. For the Thaw icon pass its icon, and isBadged when image carries the badge dot:
    /// when only its state changed, the image arrives at the end of a short change from the one before.
    /// Any other image goes up at once.
    func display(_ image: NSImage?, on button: NSButton, state: ControlItem.HidingState, icon: ControlItemImageSet?, isBadged: Bool = false) {
        guard let icon else {
            button.image = image
            return
        }
        let target = Plan.Showing(icon: Look(icon: icon, isBadged: isBadged), isRevealed: state == .showSection)
        let current = showing?.button === button ? showing?.plan : nil
        switch Plan.step(showing: current, icon: target.icon, isRevealed: target.isRevealed, isAllowed: environment.isAllowed()) {
        case .finish:
            finish(on: button, at: target, with: image)
        case .carryOn:
            showing?.image = image
        case let .play(first):
            // Turning back at the first frame lands on the final image straight away.
            guard first < Plan.frameCount, let image, let previous = showing?.image else {
                return finish(on: button, at: target, with: image)
            }
            play(from: previous, to: image, at: target, startingAt: first, on: button)
        }
    }

    /// Ends a change in progress on its final image and forgets what the icon showed, for an icon taken
    /// off the bar: it comes back without a change.
    func stop() {
        playing.cancel()
        if showing?.plan.frame != nil {
            showing?.button?.image = showing?.image
        }
        showing = nil
    }

    private func finish(on button: NSButton, at target: Plan.Showing<Look>, with image: NSImage?) {
        playing.cancel()
        showing = Showing(plan: target, image: image, button: button)
        button.image = image
    }

    private func play(from previous: NSImage, to image: NSImage, at target: Plan.Showing<Look>, startingAt first: Int, on button: NSButton) {
        let frames = frames(from: previous, to: image, look: target.icon, isRevealed: target.isRevealed)
        var plan = target
        plan.frame = first
        showing = Showing(plan: plan, image: image, button: button)
        show(first, of: frames)
        let start = environment.now()
        playing.replace { [weak self, environment] ticket in
            var shown = first
            while shown < Plan.frameCount {
                try? await environment.sleep(.seconds(Plan.interval))
                guard let self, playing.isCurrent(ticket) else { return }
                shown = Plan.dueFrame(after: shown, startedAt: first, elapsed: environment.now().timeIntervalSince(start))
                show(shown, of: frames)
            }
        }
    }

    /// Puts frame index up: one of frames, or the final image as the last.
    private func show(_ index: Int, of frames: [NSImage]) {
        let isFinal = index >= Plan.frameCount
        showing?.plan.frame = isFinal ? nil : index
        showing?.button?.image = isFinal ? showing?.image : frames[index - 1]
    }

    /// The frames between two images, drawn once and kept while the icon stays the same.
    private func frames(from previous: NSImage, to image: NSImage, look: Look, isRevealed: Bool) -> [NSImage] {
        let key = DrawnKey(look: look, isRevealed: isRevealed, fromSize: previous.size, toSize: image.size, isTemplate: image.isTemplate)
        if let frames = drawn[key] {
            return frames
        }
        let frames = (1 ..< Plan.frameCount).map { environment.draw(previous, image, Plan.frame($0)) }
        drawn = drawn.filter { $0.key.look.icon == look.icon }
        drawn[key] = frames
        return frames
    }
}
