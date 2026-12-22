//
//  ThawIconMotionTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// An icon image the way Thaw draws one: black on clear, a template unless asked otherwise.
@MainActor
private func icon(width: CGFloat = 33, height: CGFloat = 17, filled: Bool = true, isTemplate: Bool = true) -> NSImage {
    let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { bounds in
        if filled {
            NSColor.black.setFill()
            bounds.fill()
        }
        return true
    }
    image.isTemplate = isTemplate
    return image
}

@Suite("Thaw icon motion plan")
struct ThawIconMotionPlanTests {
    typealias Plan = ThawIconMotionPlan

    @Test("The icon draws in as it cross-fades, smallest and half changed midway, and ends whole at full size")
    func frames() {
        let frames = (1 ... Plan.frameCount).map(Plan.frame)
        let blends = frames.map(\.blend)

        #expect(blends == blends.sorted() && Set(blends).count == Plan.frameCount)
        #expect(frames.dropLast().allSatisfy { $0.scale < 1 })
        #expect(Plan.frame(Plan.frameCount / 2) == Plan.Frame(blend: 0.5, scale: 1 - Plan.breathDepth))
        #expect(frames.last == Plan.Frame(blend: 1, scale: 1))
    }

    @Test("Frame k one way looks like frame frameCount - k the other way, so turning back doesn't jump")
    func mirrored() {
        for index in 1 ..< Plan.frameCount {
            let there = Plan.frame(index)
            let back = Plan.frame(Plan.frameCount - index)
            #expect(abs(there.blend - (1 - back.blend)) < 1e-9)
            #expect(abs(there.scale - back.scale) < 1e-9)
        }
    }

    @Test("Each wait shows the next frame, a late one skips ahead, and none goes past the final image", arguments: [
        (shown: 1, first: 1, elapsed: 0.039, due: 2),
        (shown: 1, first: 1, elapsed: 0.13, due: 4),
        (shown: 5, first: 5, elapsed: 0.04, due: 6),
        (shown: 2, first: 1, elapsed: 9, due: 6),
    ])
    func dueFrame(shown: Int, first: Int, elapsed: TimeInterval, due: Int) {
        #expect(Plan.dueFrame(after: shown, startedAt: first, elapsed: elapsed) == due)
    }

    @Test("An image draws centred at the frame's scale, shrunk to fit first when it is larger than the frame")
    func drawRects() {
        let canvas = CGSize(width: 20, height: 10)

        #expect(Plan.drawRect(for: canvas, in: canvas, scale: 0.5) == CGRect(x: 5, y: 2.5, width: 10, height: 5))
        #expect(Plan.drawRect(for: CGSize(width: 40, height: 10), in: canvas, scale: 1) == CGRect(x: 0, y: 2.5, width: 20, height: 5))
        #expect(Plan.drawRect(for: .zero, in: canvas, scale: 1) == .zero)
    }

    @Test("Only a new state of the same icon plays, from where a change in progress has got to", arguments: [
        (showing: ThawIconMotionPlan.Showing<String>?.none, isAllowed: true, step: ThawIconMotionPlan.Step.finish),
        (showing: .init(icon: "a", isRevealed: false), isAllowed: false, step: .finish),
        (showing: .init(icon: "b", isRevealed: false), isAllowed: true, step: .finish),
        (showing: .init(icon: "a", isRevealed: true), isAllowed: true, step: .finish),
        (showing: .init(icon: "a", isRevealed: true, frame: 3), isAllowed: true, step: .carryOn),
        (showing: .init(icon: "a", isRevealed: false), isAllowed: true, step: .play(from: 1)),
        (showing: .init(icon: "a", isRevealed: false, frame: 2), isAllowed: true, step: .play(from: 5)),
    ])
    func step(showing: ThawIconMotionPlan.Showing<String>?, isAllowed: Bool, step: ThawIconMotionPlan.Step) {
        #expect(Plan.step(showing: showing, icon: "a", isRevealed: true, isAllowed: isAllowed) == step)
    }
}

// MARK: - The owner

/// Stands in for the clock and the frame drawing, so the motion runs on a plain button.
@MainActor
private final class IconWorld {
    var allowed = true
    var now = Date(timeIntervalSinceReferenceDate: 0)
    /// Waits that return at once and move the clock on; the rest last until cancelled.
    var quickSleeps = 0
    /// What the button showed each time the motion waited.
    var seen: [NSImage?] = []
    var drawn: [NSImage] = []
    let button = NSButton()

    lazy var motion = makeMotion()

    func display(_ image: NSImage, _ state: ControlItem.HidingState, icon: ControlItemImageSet? = .defaultThawIcon, isBadged: Bool = false) {
        motion.display(image, on: button, state: state, icon: icon, isBadged: isBadged)
    }

    private func makeMotion() -> ThawIconMotion {
        ThawIconMotion(environment: .init(
            isAllowed: { [unowned self] in allowed },
            draw: { [unowned self] _, to, _ in
                let frame = NSImage(size: to.size)
                drawn.append(frame)
                return frame
            },
            now: { [unowned self] in now },
            // Weak: the wait starts after a synchronous test has let go of the world.
            sleep: { [weak self] duration in
                guard let self, quickSleeps > 0 else {
                    try await Task.sleep(for: .seconds(3600))
                    return
                }
                quickSleeps -= 1
                seen.append(button.image)
                now += TimeInterval(duration.components.seconds) + TimeInterval(duration.components.attoseconds) / 1e18
            }
        ))
    }
}

@MainActor
@Suite("Thaw icon motion")
struct ThawIconMotionTests {
    private let hidden = icon()
    private let shown = icon()
    private let inBetween = ThawIconMotionPlan.frameCount - 1

    @Test("A new state puts the first frame up at once, then the frames in order and the final image")
    func playsInOrder() async {
        let world = IconWorld()
        world.display(hidden, .hideSection)
        #expect(world.button.image === hidden)

        world.quickSleeps = inBetween
        world.display(shown, .showSection)
        #expect(world.button.image === world.drawn.first)
        await mainActorQueueDrained()

        #expect(world.drawn.count == inBetween)
        #expect(world.seen.count == inBetween && zip(world.seen, world.drawn).allSatisfy { $0 === $1 })
        #expect(world.button.image === shown)
    }

    @Test("Turning back mid-change goes on from the frame that looks like the one on screen")
    func turningBack() async {
        let world = IconWorld()
        world.display(hidden, .hideSection)
        world.quickSleeps = 1
        world.display(shown, .showSection)
        await mainActorQueueDrained()
        #expect(world.button.image === world.drawn[1])

        world.quickSleeps = 1
        world.display(hidden, .hideSection)
        // Frame 2 on the way there looks like frame 4 on the way back, so the change goes on at frame 5.
        #expect(world.button.image === world.drawn.last)
        await mainActorQueueDrained()

        #expect(world.drawn.count == 2 * inBetween)
        #expect(world.button.image === hidden)
    }

    @Test("Turning back at the first frame puts the final image up at once, drawing nothing more")
    func turningBackAtOnce() {
        let world = IconWorld()
        world.display(hidden, .hideSection)
        world.display(shown, .showSection)

        world.display(hidden, .hideSection)

        #expect(world.button.image === hidden)
        #expect(world.drawn.count == inBetween)
    }

    @Test("Setting the same state again leaves the change running, and it ends on the newer image")
    func sameStateCarriesOn() async {
        let world = IconWorld()
        let newer = icon()
        world.display(hidden, .hideSection)
        world.quickSleeps = inBetween
        world.display(shown, .showSection)
        world.display(newer, .showSection)
        #expect(world.button.image === world.drawn.first)

        await mainActorQueueDrained()

        #expect(world.button.image === newer)
    }

    enum Blocker: CaseIterable {
        case turnedOff
        case otherIcon
        case otherButton
        case divider
    }

    @Test("Nothing plays while the motion is off, for another icon or button, or for a divider", arguments: Blocker.allCases)
    func blocked(blocker: Blocker) {
        let world = IconWorld()
        world.display(hidden, .hideSection)
        world.allowed = blocker != .turnedOff
        let button = blocker == .otherButton ? NSButton() : world.button
        let icon: ControlItemImageSet? = switch blocker {
        case .otherIcon: ControlItemImageSet.userSelectableThawIcons[0]
        case .divider: nil
        case .turnedOff, .otherButton: .defaultThawIcon
        }

        world.motion.display(shown, on: button, state: .showSection, icon: icon)

        #expect(button.image === shown)
        #expect(world.drawn.isEmpty)
    }

    @Test("Turning the motion off mid-change puts the final image up at once, and no frame follows it")
    func turnedOffMidChange() async {
        let world = IconWorld()
        world.display(hidden, .hideSection)
        world.quickSleeps = inBetween
        world.display(shown, .showSection)

        world.allowed = false
        world.display(shown, .showSection)
        await mainActorQueueDrained()

        #expect(world.button.image === shown)
    }

    @Test("Stopping mid-change leaves the final image up, and the icon comes back without a change")
    func stopEndsOnTheFinalImage() {
        let world = IconWorld()
        world.display(hidden, .hideSection)
        world.display(shown, .showSection)

        world.motion.stop()
        #expect(world.button.image === shown)

        world.display(hidden, .hideSection)
        #expect(world.button.image === hidden)
        #expect(world.drawn.count == inBetween)
    }

    @Test("Each direction is drawn once and kept, and drawn again for an image of another size, another icon or the badge dot")
    func framesAreKept() async {
        let world = IconWorld()
        world.display(hidden, .hideSection)
        for (image, state) in [(shown, ControlItem.HidingState.showSection), (hidden, .hideSection), (shown, .showSection), (hidden, .hideSection)] {
            world.quickSleeps = inBetween
            world.display(image, state)
            await mainActorQueueDrained()
        }
        #expect(world.drawn.count == 2 * inBetween)

        world.display(icon(width: 37), .showSection)
        #expect(world.drawn.count == 3 * inBetween)

        let other = ControlItemImageSet.userSelectableThawIcons[0]
        world.display(hidden, .hideSection, icon: other)
        world.display(shown, .showSection, icon: other)
        #expect(world.drawn.count == 4 * inBetween)

        world.display(hidden, .hideSection, icon: other, isBadged: true)
        #expect(world.button.image === hidden && world.drawn.count == 4 * inBetween, "the dot coming puts the image up at once")
        world.display(shown, .showSection, icon: other, isBadged: true)
        #expect(world.drawn.count == 5 * inBetween)
    }

    @Test("The disableIconMotion flag turns the live motion off", .scratchDefaults)
    func hiddenFlag() {
        Defaults.set(true, forKey: .disableIconMotion)
        let motion = ThawIconMotion.live()
        let button = NSButton()

        motion.display(hidden, on: button, state: .hideSection, icon: .defaultThawIcon)
        motion.display(shown, on: button, state: .showSection, icon: .defaultThawIcon)

        #expect(button.image === shown)
    }

    @Test("A frame keeps the final image's size and template flag, stays solid where both images are and fades the rest")
    func drawnFrame() throws {
        let midway = ThawIconMotionPlan.frame(ThawIconMotionPlan.frameCount / 2)
        let overlapping = ThawIconMotion.drawFrame(from: icon(width: 20, height: 20), to: icon(width: 20, height: 20), frame: midway)
        let fading = ThawIconMotion.drawFrame(from: icon(width: 20, height: 20), to: icon(width: 20, height: 20, filled: false, isTemplate: false), frame: midway)

        #expect(overlapping.size == CGSize(width: 20, height: 20) && overlapping.isTemplate && !fading.isTemplate)
        let solid = try pixels(of: overlapping)
        #expect(try #require(solid.colorAt(x: 10, y: 10)).alphaComponent > 0.98)
        // Scaled down midway, the frame leaves the corner clear.
        #expect(try #require(solid.colorAt(x: 0, y: 0)).alphaComponent == 0)
        #expect(try abs(#require(pixels(of: fading).colorAt(x: 10, y: 10)).alphaComponent - 0.5) < 0.02)
    }

    private func pixels(of image: NSImage) throws -> NSBitmapImageRep {
        let bitmap = try #require(NSBitmapImageRep.rgba(width: Int(image.size.width), height: Int(image.size.height)))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
    }
}
