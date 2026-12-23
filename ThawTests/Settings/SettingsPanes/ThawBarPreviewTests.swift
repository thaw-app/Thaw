//
//  ThawBarPreviewTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// The Thaw Bar preview and the strip under it, drawn off screen against an AppState that is never
/// started. The preview sits on a display number no Mac has, so it never samples a real wallpaper,
/// and the buttons that open the real bar are looked for and never pressed.
@MainActor
@Suite("Thaw Bar preview", .serialized, .scratchDefaults)
struct ThawBarPreviewTests {
    private typealias World = LayoutEditorWorld
    private typealias Page = OffscreenRender<AnyView>

    private static let size = CGSize(width: 640, height: 480)
    /// A display ID no Mac is given, so the preview has no screen to read.
    private static let missingDisplay = CGDirectDisplayID(0x00FF_FF00)

    private func render(_ view: some View, appState: AppState) -> Page {
        Page(settingsPage: view, appState: appState, size: Self.size)
    }

    private func preview(
        _ world: World,
        layout: ThawBarLayout = .horizontal,
        columns: Int = 3,
        useThawBar: Bool = true,
        displayID: CGDirectDisplayID? = ThawBarPreviewTests.missingDisplay,
        trims: Bool = false,
        names: Bool = false
    ) -> Page {
        render(
            ThawBarPreview(
                itemManager: world.appState.itemManager,
                layout: layout,
                gridColumns: columns,
                useThawBar: useThawBar,
                displayID: displayID,
                itemSpacing: 8,
                trimsItemMargins: trims,
                itemScale: 1,
                showsItemNames: names
            ),
            appState: world.appState
        )
    }

    private func drawn(_ page: Page) async throws -> Data {
        if let pixels = await page.pixels(until: { $0.contains { $0 != 0 } }) {
            return pixels
        }
        return try page.pixels()
    }

    private func seatHidden(_ world: World, _ titles: [String]) {
        world.seat(titles.map(World.item), in: .hidden)
    }

    @Test("With nothing hidden the preview says so, and Open Layout goes to the Layout page")
    func emptyPreview() async throws {
        let world = World()
        let page = preview(world)
        _ = await page.texts(once: "Nothing in Hidden")
        let message = "Nothing in Hidden to preview. Drag items into Hidden in Layout to see them here."
        #expect(page.texts().contains(message))

        world.appState.navigationState.settingsNavigationIdentifier = .displays
        try page.press("Open Layout")
        #expect(world.appState.navigationState.settingsNavigationIdentifier == .menuBarLayout)
    }

    @Test("The empty message is drawn in the bar's text colour, not the window's")
    func emptyMessageInk() throws {
        let message = ThawBarPreviewEmptyMessage(section: .alwaysHidden)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .environment(\.colorScheme, .light)
        let pixels = try [UInt8](OffscreenRender(message, size: CGSize(width: 320, height: 80)).pixels())
        // Four bytes a pixel, the last its alpha: a light pixel is light in the three before it.
        let hasLightPixel = stride(from: 0, to: pixels.count - 3, by: 4).contains { pixels[$0 ..< $0 + 3].allSatisfy { $0 > 200 } }
        #expect(hasLightPixel, "white text on the black bar")
    }

    @Test("Hidden items replace the message, and each arrangement draws them its own way")
    func arrangements() async throws {
        let world = World()
        seatHidden(world, ["Alpha", "Beta", "Gamma", "Delta", "Epsilon"])
        let empty = try await drawn(preview(World()))

        var drawings: [ThawBarLayout: Data] = [:]
        for layout in [ThawBarLayout.horizontal, .vertical, .grid] {
            let page = preview(world, layout: layout)
            let pixels = try await drawn(page)
            #expect(!page.texts().contains { $0.hasPrefix("Nothing in Hidden") }, "\(layout) shows the items")
            #expect(pixels != empty, "\(layout) draws something other than the empty message")
            drawings[layout] = pixels
        }
        #expect(drawings[.horizontal] != drawings[.vertical])
        #expect(drawings[.horizontal] != drawings[.grid])
        #expect(drawings[.vertical] != drawings[.grid])

        let twoColumns = try await drawn(preview(world, layout: .grid, columns: 2))
        let fiveColumns = try await drawn(preview(world, layout: .grid, columns: 5))
        #expect(twoColumns != fiveColumns, "the grid follows its column count")

        let named = try await drawn(preview(world, names: true))
        #expect(named != drawings[.horizontal], "the names show under the items")
    }

    @Test("With Always Hidden on, the preview can show either section, and says when one is empty")
    func alwaysHiddenSection() async throws {
        let world = World()
        world.appState.settings.layout.enableAlwaysHiddenSection = true
        seatHidden(world, ["Alpha", "Beta"])
        let page = preview(world)
        let hidden = try await drawn(page)
        #expect(!page.texts().contains { $0.hasPrefix("Nothing in") })

        let always = try #require(page.elements().first {
            OffscreenAccessibility.role(of: $0) == .radioButton && OffscreenAccessibility.label(of: $0) == "Always Hidden"
        })
        OffscreenAccessibility.press(always)
        let message = "Nothing in Always Hidden to preview. Drag items into Always Hidden in Layout to see them here."
        await page.settle { page.texts().contains(message) }
        #expect(page.texts().contains(message))
        #expect(try page.pixels() != hidden)

        world.appState.itemManager.itemCache[.alwaysHidden] = [World.item("Zeta")]
        await page.settle { !page.texts().contains(message) }
        #expect(!page.texts().contains(message), "an item in Always Hidden fills the section")
    }

    @Test("A border in the bar's appearance is drawn around the preview")
    func borderIsDrawn() async throws {
        let world = World()
        seatHidden(world, ["Alpha", "Beta"])
        var configuration = world.appState.appearanceManager.configuration
        configuration.thawBarAppearance.overridesMenuBar = true
        configuration.thawBarAppearance.hasBorder = false
        configuration.thawBarAppearance.borderWidth = 4
        configuration.thawBarAppearance.borderColor = NSColor.systemRed.cgColor
        world.appState.appearanceManager.configuration = configuration
        let page = preview(world)
        let plain = try await drawn(page)

        configuration.thawBarAppearance.hasBorder = true
        world.appState.appearanceManager.configuration = configuration
        let bordered = await page.pixels { $0 != plain }
        #expect(bordered != nil, "the border stroke changes the drawing")
    }

    @Test("Under the preview, the strip says where the real bar opens")
    func footerWithoutDisplay() async throws {
        let world = World()
        let none = render(ThawBarPreviewFooter(useThawBar: true, displayID: nil), appState: world.appState)
        _ = await none.texts(once: "Preview uses the current")
        #expect(none.texts().contains("Pick a connected display to open the \(Constants.displayName) Bar."))
        #expect(none.texts().contains("Preview uses the current hidden section. The real \(Constants.displayName) Bar opens on a connected display."))
        #expect(none.elements().allSatisfy { OffscreenAccessibility.role(of: $0) != .button }, "there is nothing to open")

        let gone = render(ThawBarPreviewFooter(useThawBar: true, displayID: Self.missingDisplay), appState: world.appState)
        _ = await gone.texts(once: "Preview uses the current")
        #expect(gone.texts().contains("Reconnect this display to open the \(Constants.displayName) Bar."))
        #expect(gone.elements().allSatisfy { OffscreenAccessibility.role(of: $0) != .button })

        let alwaysOnly = render(
            ThawBarPreviewFooter(useThawBar: false, displayID: Self.missingDisplay, alwaysHiddenOnly: true),
            appState: world.appState
        )
        _ = await alwaysOnly.texts(once: "Preview uses the current")
        #expect(alwaysOnly.texts().contains(
            "Preview uses the current Always Hidden section. The real \(Constants.displayName) Bar opens on a connected display."
        ))
    }

    @Test("On a connected display the strip offers to open the bar, or to turn it on first")
    func footerWithDisplay() async throws {
        try requireDisplay()
        let world = World()
        let displayID = try #require(NSScreen.screens.first?.displayID)
        let on = render(ThawBarPreviewFooter(useThawBar: true, displayID: displayID), appState: world.appState)
        _ = await on.texts(once: "Preview uses the current")
        #expect(!on.elements(role: .button, label: "Open \(Constants.displayName) Bar").isEmpty)
        #expect(on.elements(role: .button, label: "Turn On & Open").isEmpty)
        #expect(on.texts().contains("Preview uses the current hidden section. Open the real \(Constants.displayName) Bar to use it."))

        let off = render(ThawBarPreviewFooter(useThawBar: false, displayID: displayID), appState: world.appState)
        _ = await off.texts(once: "Preview uses the current")
        #expect(!off.elements(role: .button, label: "Turn On & Open").isEmpty)
        #expect(off.elements(role: .button, label: "Open \(Constants.displayName) Bar").isEmpty)
        #expect(off.texts().contains(
            "Preview uses the current hidden section. On this display, the \(Constants.displayName) Bar opens only when hidden items don't fit in the menu bar."
        ))
    }

    /// Presses a button with the settings process's link set to one that keeps what it is asked to send,
    /// so the app is asked to open the bar and nothing opens here. The link is put back before anything
    /// suspends, so no other suite's page sees it.
    private func pressWithLink(_ label: String, on page: Page) throws -> [ThawBarSettingsLink.Open] {
        var sent = [SettingsLinkMessage]()
        let previous = SettingsRemote.current
        SettingsRemote.current = SettingsRemote { sent.append($0) }
        defer { SettingsRemote.current = previous }
        try page.press(label)
        return sent.compactMap { message in
            guard case let .command(name: ThawBarSettingsLink.open, payload) = message else { return nil }
            return SettingsLinkPayload.decode(ThawBarSettingsLink.Open.self, from: payload)
        }
    }

    @Test("Open Thaw Bar asks the app to open the section the preview shows, on the preview's display")
    func openBar() async throws {
        try requireDisplay()
        let world = World()
        let displayID = try #require(NSScreen.screens.first?.displayID)
        let hidden = render(ThawBarPreviewFooter(useThawBar: true, displayID: displayID), appState: world.appState)
        _ = await hidden.texts(once: "Preview uses the current")
        let opened = try pressWithLink("Open \(Constants.displayName) Bar", on: hidden)
        #expect(opened.map(\.section) == [.hidden])
        #expect(opened.map(\.displayID) == [displayID])

        let alwaysHidden = render(
            ThawBarPreviewFooter(useThawBar: false, displayID: displayID, alwaysHiddenOnly: true),
            appState: world.appState
        )
        _ = await alwaysHidden.texts(once: "Preview uses the current")
        #expect(alwaysHidden.texts().contains { $0.contains("current Always Hidden section") })
        let openedAlwaysHidden = try pressWithLink("Open \(Constants.displayName) Bar", on: alwaysHidden)
        #expect(openedAlwaysHidden.map(\.section) == [.alwaysHidden], "Always Hidden opens without the bar being on for Hidden")
    }

    @Test("Turn On & Open turns the bar on for the display, then asks the app to open it")
    func turnOnAndOpen() async throws {
        try requireDisplay()
        let world = World()
        let settings = world.appState.settings.displaySettings
        let displayID = try #require(NSScreen.screens.first?.displayID)
        let uuid = try #require(Bridging.getDisplayUUIDString(for: displayID))
        settings.updateConfiguration(forDisplayUUID: uuid) { $0.withUseThawBar(false) }
        let page = render(ThawBarPreviewFooter(useThawBar: false, displayID: displayID), appState: world.appState)
        _ = await page.texts(once: "Preview uses the current")

        let opened = try pressWithLink("Turn On & Open", on: page)
        #expect(settings.configuration(forUUID: uuid).useThawBar)
        #expect(opened.map(\.section) == [.hidden])
        #expect(opened.first?.settings == settings.snapshot, "the app opens the bar with the setting just turned on")
    }

    @Test("The stage draws a plain backdrop when the display has no colour sample")
    func stageWithoutSample() async throws {
        let world = World()
        let page = render(
            ThawBarPreviewStage(displayID: Self.missingDisplay) { Text(verbatim: "Inside") },
            appState: world.appState
        )
        _ = try await drawn(page)
        #expect(page.texts().contains("Inside"))
        // The words show with or without a backdrop, so a point of the stage beside them is read too.
        await page.settle { (try? alpha(of: page, x: 0.1, y: 0.5)) ?? 0 > 0 }
        #expect(try alpha(of: page, x: 0.1, y: 0.5) > 0, "the backdrop fills the stage beside its content")
        #expect(try alpha(of: page, x: 0.1, y: 0.05) == 0, "and stops where the stage does")
    }

    /// How opaque the drawing is at a point, given as fractions of the page's width and height.
    private func alpha(of page: Page, x: Double, y: Double) throws -> CGFloat {
        page.host.layoutSubtreeIfNeeded()
        let bitmap = try #require(page.host.bitmapImageRepForCachingDisplay(in: page.host.bounds))
        page.host.cacheDisplay(in: page.host.bounds, to: bitmap)
        let point = (x: Int(Double(bitmap.pixelsWide) * x), y: Int(Double(bitmap.pixelsHigh) * y))
        return try #require(bitmap.colorAt(x: point.x, y: point.y)).alphaComponent
    }

    /// A tile of the given point size at 2x, transparent except for the ink rectangle.
    private static func tile(width: Int, height: Int, ink: CGRect?) throws -> NSImage {
        let context = try #require(CGContext(
            data: nil, width: width * 2, height: height * 2, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        if let ink {
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.fill(ink.applying(CGAffineTransform(scaleX: 2, y: 2)))
        }
        let image = try #require(context.makeImage())
        return NSImage(cgImage: image, size: CGSize(width: width, height: height))
    }

    @Test("Trimming a tile drops its transparent sides as the Thaw Bar trims a picture, and keeps its height")
    func trimsTileSides() throws {
        let tile = try Self.tile(width: 20, height: 16, ink: CGRect(x: 6, y: 2, width: 8, height: 12))
        let trimmed = ThawBarPreview.trimmingSides(of: tile)
        #expect(trimmed.size == CGSize(width: 8, height: 16))
        let full = try Self.tile(width: 20, height: 16, ink: CGRect(x: 0, y: 2, width: 20, height: 12))
        #expect(ThawBarPreview.trimmingSides(of: full) === full, "nothing to trim leaves the tile as it is")
        let empty = try Self.tile(width: 20, height: 16, ink: nil)
        #expect(ThawBarPreview.trimmingSides(of: empty) === empty, "a blank tile isn't trimmed to nothing")
    }

    @Test("With the trim on, the preview draws an item's picture without its empty sides, as the Thaw Bar does")
    func trimsPictures() async throws {
        let world = World()
        seatHidden(world, ["Alpha", "Beta"])
        for item in world.appState.itemManager.itemCache[.hidden] {
            let picture = try ItemsFixture.glyph(
                width: 20, height: 16, ink: CGRect(x: 6, y: 2, width: 8, height: 12), color: CGColor(gray: 0, alpha: 1)
            )
            world.appState.imageCache.setCapture(picture, for: item.tag)
        }
        let kept = try await drawn(preview(world))
        let trimmed = try await drawn(preview(world, trims: true))
        #expect(kept != trimmed, "trimming narrows each picture")
    }
}
