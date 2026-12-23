//
//  RevealCapturePrewarmTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Reveal capture prewarm")
struct RevealCapturePrewarmTests {
    /// The bar and the cache a prewarm reads, and everything it did.
    @MainActor
    private final class World {
        var sections: [MenuBarSection.Name: [MenuBarItem]] = [:]
        var appIsGone = false
        var locked: Set<String> = []
        var mayReveal = true
        var nativeOverflow = false
        var images: [MenuBarItemTag: MenuBarItemGlyphCapture] = [:]
        var blacklisted: Set<MenuBarItemTag> = []
        var displayID: CGDirectDisplayID = 42
        var newPictures: Set<MenuBarItemTag> = []
        /// Items the capture stops before, as when a display change ends it.
        var unreached: Set<MenuBarItemTag> = []
        var retakeLedger: GlyphRetakeLedger?

        var forgotten: [Set<MenuBarItemTag>] = []
        var captured: [(items: [MenuBarItemTag], displayID: CGDirectDisplayID)] = []
        var saves = 0
        var onCapture: () -> Void = {}
        let slot = RevealCaptureSlot()

        func prewarm() -> RevealCapturePrewarm {
            RevealCapturePrewarm(
                slot: slot,
                isLocked: { self.locked.contains($0) },
                mayReveal: { self.mayReveal },
                sectionItems: { self.appIsGone ? nil : self.sections[$0] ?? [] },
                displayID: { self.displayID },
                isNativeOverflowActive: { _ in self.nativeOverflow },
                cachedImage: { self.images[$0] },
                wouldAttemptCapture: { !self.blacklisted.contains($0.tag) },
                forgetFailures: { self.forgotten.append($0) },
                captureSection: { items, displayID in
                    self.captured.append((items.map(\.tag), displayID))
                    self.onCapture()
                    for item in items where self.newPictures.contains(item.tag) {
                        self.slot.tally?.tags.insert(item.tag)
                    }
                    return items.filter { !self.unreached.contains($0.tag) }
                },
                save: { self.saves += 1 },
                retakeLedger: retakeLedger
            )
        }

        func run(_ sections: [MenuBarSection.Name], onlyMissingImages: Bool = true, tally: RequestedCaptureTally? = nil) async {
            await prewarm().capture(sections: sections, onlyMissingImages: onlyMissingImages, tally: tally)
        }
    }

    private static func item(_ title: String, namespace: MenuBarItemTag.Namespace = .string("com.example.prewarm"), width: CGFloat = 24) -> MenuBarItem {
        ItemsFixture.item(
            title, tag: MenuBarItemTag(namespace: namespace, title: title, windowID: 9, instanceIndex: 0),
            x: 900, y: 4, width: width, windowID: 9, ownerPID: 1, sourcePID: 1
        )
    }

    /// Solid ink, pixelWidth wide at scale 2, with inset clear pixels on each side.
    private static func glyph(pixelWidth: Int, inset: Int = 0) throws -> MenuBarItemGlyphCapture {
        try ItemsFixture.glyph(
            width: pixelWidth, height: 48, scale: 2,
            ink: CGRect(x: inset, y: 0, width: pixelWidth - inset * 2, height: 48), color: CGColor(gray: 0, alpha: 1)
        )
    }

    @Test("Hidden items need pictures while one lacks a picture a capture could take")
    func hiddenItemsNeedPictures() throws {
        let world = World()
        let pictured = Self.item("Pictured"), missing = Self.item("Missing"), visible = Self.item("Visible")
        world.sections[.visible] = [visible]
        world.sections[.hidden] = [pictured]
        world.images[pictured.tag] = try Self.glyph(pixelWidth: 48)
        #expect(!world.prewarm().hiddenItemsNeedPictures, "a visible item without one doesn't count")

        world.sections[.alwaysHidden] = [missing]
        #expect(world.prewarm().hiddenItemsNeedPictures)
        #expect(world.prewarm().itemsNeedingPictures == [missing.tag.tagIdentifier])

        #expect(world.prewarm().itemsCapturableNow == [missing.tag.tagIdentifier])
        world.nativeOverflow = true
        #expect(world.prewarm().itemsCapturableNow.isEmpty, "a full bar leaves a capture nothing to reveal")
        world.nativeOverflow = false
        world.mayReveal = false
        #expect(world.prewarm().itemsCapturableNow.isEmpty)
        world.mayReveal = true

        world.blacklisted = [missing.tag]
        #expect(!world.prewarm().hiddenItemsNeedPictures, "an item that keeps failing isn't offered again")

        world.blacklisted = []
        world.appIsGone = true
        #expect(!world.prewarm().hiddenItemsNeedPictures)
    }

    @Test("An automatic pass retakes a picture that no longer fits its item, once a session")
    func retakesStaleWidthOnce() async throws {
        let world = World()
        world.retakeLedger = GlyphRetakeLedger()
        // A picture taken at a wider spacing: 22 pt of picture for a 36 pt item, and one that fits.
        let stale = Self.item("Stale", width: 36), fits = Self.item("Fits")
        world.sections[.hidden] = [stale, fits]
        world.images[stale.tag] = try Self.glyph(pixelWidth: 44)
        world.images[fits.tag] = try Self.glyph(pixelWidth: 48)

        await world.run([.hidden])
        await world.run([.hidden])

        #expect(world.captured.map(\.items) == [[stale.tag]])
    }

    @Test("The width-retake limit holds for the whole pass, not for each section")
    func widthRetakeLimitSpansSections() async throws {
        let world = World()
        world.retakeLedger = GlyphRetakeLedger()
        let hidden = (0 ..< 2).map { Self.item("Hidden\($0)", width: 36) }
        let always = (0 ..< 2).map { Self.item("Always\($0)", width: 36) }
        world.sections[.hidden] = hidden
        world.sections[.alwaysHidden] = always
        for item in hidden + always {
            world.images[item.tag] = try Self.glyph(pixelWidth: 44)
        }

        await world.run([.hidden, .alwaysHidden])

        #expect(world.captured.flatMap(\.items).count == GlyphRetakeLedger.widthRetakesPerPass)
        #expect(world.captured.map(\.items) == [hidden.map(\.tag), [always[0].tag]])
    }

    @Test("A screen locked during the capture leaves its width retakes due")
    func lockedCaptureLeavesRetakesDue() async throws {
        let world = World()
        world.retakeLedger = GlyphRetakeLedger()
        let stale = Self.item("Stale", width: 36)
        world.sections[.hidden] = [stale]
        world.images[stale.tag] = try Self.glyph(pixelWidth: 44)
        world.locked = ["recording width retakes"]

        await world.run([.hidden])
        world.locked = []
        await world.run([.hidden])

        #expect(world.captured.map(\.items) == [[stale.tag], [stale.tag]])
    }

    @Test("A width retake the capture stopped before stays due; one it reached is used up")
    func unreachedRetakeStaysDue() async throws {
        let world = World()
        world.retakeLedger = GlyphRetakeLedger()
        let reached = Self.item("Reached", width: 36), stopped = Self.item("Stopped", width: 36)
        world.sections[.hidden] = [reached, stopped]
        world.images[reached.tag] = try Self.glyph(pixelWidth: 44)
        world.images[stopped.tag] = try Self.glyph(pixelWidth: 44)
        world.unreached = [stopped.tag]

        await world.run([.hidden])
        world.unreached = []
        await world.run([.hidden])

        #expect(world.captured.map(\.items) == [[reached.tag, stopped.tag], [stopped.tag]])
    }

    @Test("Without a ledger, or on a pass that retakes everything, the ledger's once isn't used up")
    func retakeEverythingLeavesTheLedger() async throws {
        let world = World()
        let stale = Self.item("Stale", width: 36)
        world.sections[.hidden] = [stale]
        world.images[stale.tag] = try Self.glyph(pixelWidth: 44)

        await world.run([.hidden])
        #expect(world.captured.isEmpty, "no ledger, no width retake")

        world.retakeLedger = GlyphRetakeLedger()
        await world.run([.hidden], onlyMissingImages: false)
        await world.run([.hidden])

        #expect(world.captured.map(\.items) == [[stale.tag], [stale.tag]])
    }

    @Test("The visible section and repeats are dropped, in request order")
    func prewarmSections() {
        #expect(RevealCapturePrewarm.prewarmSections([.alwaysHidden, .visible, .hidden, .alwaysHidden]) == [.alwaysHidden, .hidden])
    }

    @Test("Control Center modules are left out; blank and ordinary items are not")
    func skips() {
        let module = Self.item("com.apple.menuextra.wifi", namespace: .menuBarAgent)
        let blank = Self.item("Blank", width: 2)
        let normal = Self.item("Normal")
        #expect(RevealCapturePrewarm.skips(module))
        #expect(RevealCapturePrewarm.skips(Self.item("com.apple.menuextra.bluetooth", namespace: .menuBarAgent)))
        #expect(!RevealCapturePrewarm.skips(blank))
        #expect(!RevealCapturePrewarm.skips(normal))
    }

    @Test("A missing-only prewarm reveals the items without a trusted picture, blank ones included")
    func missingOnlyFilter() async throws {
        let world = World()
        let good = Self.item("Good"), narrow = Self.item("Narrow"), none = Self.item("None")
        let blank = Self.item("Blank", width: 2), failing = Self.item("Failing")
        world.sections[.hidden] = [good, narrow, none, blank, failing]
        world.images[good.tag] = try Self.glyph(pixelWidth: 40)
        world.images[narrow.tag] = try Self.glyph(pixelWidth: 4)
        world.blacklisted = [failing.tag]

        await world.run([.hidden])

        #expect(world.captured.map(\.items) == [[narrow.tag, none.tag, blank.tag]])
        #expect(world.captured.map(\.displayID) == [42])
        #expect(world.forgotten.isEmpty, "A pass that keeps no tally keeps its failures")
        #expect(world.saves == 1)
        #expect(!world.slot.isHeld)
    }

    @Test("A retake reveals every item that is not skipped and forgets the sections' failures first")
    func retakeForgetsFailures() async throws {
        let world = World()
        let good = Self.item("Good"), always = Self.item("Always")
        world.sections[.hidden] = [good]
        world.sections[.alwaysHidden] = [always]
        world.images[good.tag] = try Self.glyph(pixelWidth: 40)

        await world.run([.hidden, .alwaysHidden], onlyMissingImages: false)

        #expect(world.forgotten == [[good.tag, always.tag]])
        #expect(world.captured.map(\.items) == [[good.tag], [always.tag]])
    }

    @Test("Native overflow on the display leaves the section out")
    func nativeOverflowSkipsTheSection() async {
        let world = World()
        world.sections[.hidden] = [Self.item("Overflowed")]
        world.nativeOverflow = true

        await world.run([.hidden])

        #expect(world.captured.isEmpty)
        #expect(world.saves == 1)
    }

    @Test("A locked screen or a closed gate ends the prewarm before it takes the slot or saves", arguments: [0, 1])
    func refusedBeforeTheSlot(reason: Int) async {
        let world = World()
        world.sections[.hidden] = [Self.item("Hidden")]
        if reason == 0 {
            world.locked = ["prewarmConcealedImages"]
        } else {
            world.mayReveal = false
        }

        await world.run([.hidden], onlyMissingImages: false)

        #expect(world.captured.isEmpty)
        #expect(world.forgotten.isEmpty)
        #expect(world.saves == 0)
    }

    @Test("A screen locked while the prewarm waited its turn ends it without saving, and frees the slot")
    func lockedAfterTheWait() async {
        let world = World()
        world.sections[.hidden] = [Self.item("Hidden")]
        world.locked = ["queued prewarm"]

        await world.run([.hidden])

        #expect(world.captured.isEmpty)
        #expect(world.saves == 0)
        #expect(!world.slot.isHeld)
    }

    @Test("An app that went away stops the walk, and the pass still saves")
    func appGoneStopsTheWalk() async {
        let world = World()
        world.sections[.hidden] = [Self.item("Hidden")]
        world.appIsGone = true

        await world.run([.hidden], onlyMissingImages: false)

        #expect(world.forgotten.isEmpty)
        #expect(world.captured.isEmpty)
        #expect(world.saves == 1)
    }

    @Test("A cancelled prewarm reveals nothing")
    func cancelledBeforeStart() async {
        let world = World()
        world.sections[.hidden] = [Self.item("Hidden")]
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            await world.run([.hidden])
        }
        await task.value

        #expect(world.captured.isEmpty)
    }

    @Test("A prewarm cancelled while it captures one section leaves the next one hidden")
    func cancelledBetweenSections() async {
        let world = World()
        let hidden = Self.item("Hidden")
        world.sections[.hidden] = [hidden]
        world.sections[.alwaysHidden] = [Self.item("Always")]
        world.onCapture = { withUnsafeCurrentTask { $0?.cancel() } }

        await Task { @MainActor in await world.run([.hidden, .alwaysHidden]) }.value

        #expect(world.captured.map(\.items) == [[hidden.tag]])
        #expect(world.saves == 1, "the pictures already taken are kept")
        #expect(!world.slot.isHeld)
    }

    @Test("Capture Hidden Items counts new pictures and kept ones, and tries only weak ones unless retaking all", arguments: [false, true])
    func captureHiddenItems(retakingAll: Bool) async throws {
        let world = World()
        let good = Self.item("Good"), weak = Self.item("Weak"), module = Self.item("com.apple.menuextra.wifi", namespace: .menuBarAgent)
        world.sections[.hidden] = [good, weak, module]
        world.images[good.tag] = try Self.glyph(pixelWidth: 40, inset: 6)
        world.newPictures = [weak.tag]

        let result = await world.prewarm().captureHiddenItems(retakingAll: retakingAll)

        #expect(world.captured.map(\.items) == [retakingAll ? [good.tag, weak.tag] : [weak.tag]])
        if retakingAll {
            #expect(result == HiddenItemCaptureResult(captured: 1, total: 2, missing: [good.displayName]))
        } else {
            #expect(result == HiddenItemCaptureResult(captured: 1, total: 1, missing: [], kept: 1))
        }
    }

    @Test("Capture Hidden Items retakes a picture clipped at its left edge; an automatic prewarm leaves it")
    func clippedPictureIsRetakenOnRequest() async throws {
        let world = World()
        let good = Self.item("Good"), clipped = Self.item("Clipped")
        world.sections[.hidden] = [good, clipped]
        world.images[good.tag] = try Self.glyph(pixelWidth: 40, inset: 6)
        world.images[clipped.tag] = try Self.glyph(pixelWidth: 40)
        world.newPictures = [clipped.tag]

        await world.run([.hidden])
        #expect(world.captured.isEmpty, "An icon that draws to its edge must not be revealed on every open")

        let result = await world.prewarm().captureHiddenItems(retakingAll: false)
        #expect(world.captured.map(\.items) == [[clipped.tag]])
        #expect(result == HiddenItemCaptureResult(captured: 1, total: 1, missing: [], kept: 1))
    }

    @Test("A prewarm given identifiers reveals none of the other items missing a picture")
    func onlyNamedItemsAreRevealed() async {
        let world = World()
        let tried = Self.item("Tried"), new = Self.item("New")
        world.sections[.hidden] = [tried, new]
        world.sections[.alwaysHidden] = [Self.item("Other")]

        await world.prewarm().capture(
            sections: [.hidden, .alwaysHidden], onlyMissingImages: true, among: [new.tag.tagIdentifier], tally: nil
        )
        #expect(world.captured.map(\.items) == [[new.tag]])
    }

    @Test("Capture Hidden Items reports nothing when no capture can run")
    func captureHiddenItemsRefused() async {
        let world = World()
        world.mayReveal = false
        #expect(await world.prewarm().captureHiddenItems(retakingAll: false) == nil)
        #expect(world.captured.isEmpty)
    }

    @Test("Capture Hidden Items on a full menu bar reveals nothing and says the bar is full", arguments: [false, true])
    func captureHiddenItemsOnFullBar(retakingAll: Bool) async {
        let world = World()
        let weak = Self.item("Weak")
        world.sections[.hidden] = [weak]
        world.newPictures = [weak.tag]
        world.nativeOverflow = true

        let result = await world.prewarm().captureHiddenItems(retakingAll: retakingAll)

        #expect(result == .fullBar)
        #expect(world.captured.isEmpty)
        #expect(world.forgotten.isEmpty, "a capture that never ran leaves earlier failures counted")
    }
}
