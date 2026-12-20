//
//  LayoutBarItemInspectorTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// The item inspector popover and the icon picker, rendered off screen against throwaway settings.
@MainActor
@Suite("Layout bar inspector and icon picker", .serialized, .scratchDefaults)
struct LayoutBarItemInspectorTests {
    private typealias World = LayoutEditorWorld

    private static let iconNote = String(localized: "The \(Constants.displayName) icon has to stay in Visible.")

    private func inspector(
        _ item: MenuBarItem,
        orderedItems: [MenuBarItem],
        world: World,
        section: MenuBarSection.Name = .hidden,
        onClose: @escaping (Bool) -> Void = { _ in }
    ) -> some View {
        LayoutBarItemInspector(
            item: item,
            section: section,
            orderedItems: orderedItems,
            appState: world.appState,
            onClose: onClose
        )
    }

    @Test("The inspector lays out at its base width and grows a line for the item's position")
    func inspectorLayout() throws {
        let world = World()
        let alpha = World.item("Alpha")
        let beta = World.item("Beta")
        world.seat([alpha, beta], in: .hidden)

        let placed = OffscreenRender(inspector(alpha, orderedItems: [beta, alpha], world: world), size: CGSize(width: 268, height: 400))
        let unplaced = OffscreenRender(inspector(alpha, orderedItems: [], world: world), size: CGSize(width: 268, height: 400))
        #expect(placed.host.fittingSize.width == 268)
        #expect(placed.host.fittingSize.height > unplaced.host.fittingSize.height, "the Position line adds a row")
        #expect(try placed.pixels().contains { $0 != 0 })
    }

    @Test("A custom name and a reveal switch the user turned on are what the inspector opens with")
    func inspectorReadsStoredState() throws {
        let world = World()
        var alpha = World.item("Alpha")
        alpha.customName = "Renamed"
        MenuBarItemAlertReveals.setEnabled(true, for: alpha.tag.tagIdentifier)
        let size = CGSize(width: 268, height: 400)
        let stored = try OffscreenRender(inspector(alpha, orderedItems: [alpha], world: world), size: size).pixels()

        alpha.customName = nil
        MenuBarItemAlertReveals.setEnabled(false, for: alpha.tag.tagIdentifier)
        let plain = try OffscreenRender(inspector(alpha, orderedItems: [alpha], world: world), size: size).pixels()
        #expect(stored != plain)
    }

    @Test("The inspector's column stays at its base width, and widens for a section picker that needs more room")
    func columnWidth() {
        let picker = ThawPillPicker(
            selection: .constant(MenuBarSection.Name.hidden),
            options: MenuBarSection.Name.allCases.map { ThawPillPicker.Option($0, title: $0.localized) }
        )
        let natural = NSHostingView(rootView: picker).fittingSize.width
        #expect(natural > 240, "Always Hidden's title makes the three pills wider than the room inside the padding")
        #expect(NSHostingView(rootView: AtLeastWidth(268) { Divider().padding(14) }).fittingSize.width == 268)
        #expect(NSHostingView(rootView: AtLeastWidth(268) { VStack { picker; Divider() }.padding(14) }).fittingSize.width == natural + 28)
    }

    @Test("Closing the inspector keeps a name the user did not change")
    func closingKeepsTheName() async {
        let world = World()
        var alpha = World.item("Alpha")
        alpha.customName = "Kept"
        let render = OffscreenRender(AnyView(inspector(alpha, orderedItems: [alpha], world: world)), size: CGSize(width: 268, height: 400))
        render.host.rootView = AnyView(EmptyView())
        await render.settle(within: .milliseconds(200)) { false }
        #expect(alpha.customName == "Kept")
    }

    @Test("Visibility offers the sections that are on and says why macOS keeps an item out of one, before anyone tries")
    func visibilityChoices() throws {
        let world = World()
        let alpha = World.item("Alpha")
        let free = LayoutVisibilityChoices(item: alpha, section: .hidden, appState: world.appState)
        #expect(free.options.map(\.section) == MenuBarSearchItemActions.moveDestinations(appState: world.appState).compactMap(\.self))
        #expect(free.canMove && free.note == nil && free.allows(.visible) && !free.allows(.hidden))

        let icon = LayoutVisibilityChoices(item: World.item(.visibleControlItem), section: .visible, appState: world.appState)
        #expect(!icon.canMove && !icon.allows(.hidden))
        #expect(icon.note == Self.iconNote)

        let clock = World.item(.clock)
        world.appState.settings.layout.enableNativeAppHiding = true
        try #require(!world.appState.settings.layout.enableExperimentalSystemItemHiding)
        try #require(!MenuBarBackendProvider.current.canAssign(clock, to: .hidden, experimentalSystemItemHiding: false))
        let apple = LayoutVisibilityChoices(item: clock, section: .visible, appState: world.appState)
        let refusal = MenuBarSearchItemActions.assignmentRefusal(for: clock, to: .hidden, experimentalSystemItemHiding: false)
        #expect(apple.options.first { $0.section == .hidden }?.reason == refusal.message, "in the words a refused move posts")
        #expect(!apple.allows(.hidden))
    }

    @Test("The inspector's choice and All Actions close it only when they do something")
    func visibilityControl() async throws {
        let world = World()
        var closes = [Bool]()
        let icon = World.item(.visibleControlItem)
        let locked = OffscreenRender(inspector(icon, orderedItems: [icon], world: world, section: .visible) { closes.append($0) }, size: CGSize(width: 268, height: 400))
        #expect(await locked.texts(once: Self.iconNote).contains(Self.iconNote))
        for section in [MenuBarSection.Name.visible, .hidden] {
            let segment = try #require(locked.elements(role: .radioButton, label: section.localizedName).first)
            OffscreenAccessibility.press(segment)
        }
        #expect(closes.isEmpty, "the icon stays, and the popover with it")
        try locked.press("All Actions…")
        #expect(closes == [true])
    }

    @Test("The inspector has a recorder for the item's shortcut in Full Mode, and none in Simple Mode")
    func shortcut() async {
        let world = World()
        let alpha = World.item("Alpha")
        world.appState.menuBarManager.itemHotkeys[alpha.uniqueIdentifier] = Hotkey(action: .openMenuBarItem)
        let texts = { () async -> [String] in
            let render = OffscreenRender(inspector(alpha, orderedItems: [alpha], world: world), size: CGSize(width: 268, height: 500))
            return await render.texts(once: "Show when its icon changes")
        }
        #expect(await texts().contains("Record Shortcut"))
        world.appState.settings.general.simpleMode = true
        #expect(await !texts().contains("Record Shortcut"))
    }

    @Test("The icon picker offers the app's icons, or says it found none")
    func iconPicker() throws {
        let world = World()
        let alpha = World.item("Alpha")
        let size = CGSize(width: 460, height: 420)
        let icon = try #require(NSImage(systemSymbolName: "star", accessibilityDescription: nil))
        let candidates = [
            BundledStatusIcon.Candidate(name: "star", image: icon, isLoose: true),
            BundledStatusIcon.Candidate(name: "star2", image: icon, isLoose: false),
        ]
        let withIcons = try OffscreenRender(
            ItemIconPickerView(item: alpha, candidates: candidates, onDone: {}).environment(world.appState),
            size: size
        ).pixels()
        let empty = try OffscreenRender(
            ItemIconPickerView(item: alpha, candidates: [], onDone: {}).environment(world.appState),
            size: size
        ).pixels()
        #expect(withIcons.contains { $0 != 0 })
        #expect(withIcons != empty)
    }
}

/// The inspector's header glyph and its warning for system modules, rendered off screen.
@MainActor
@Suite("Layout bar inspector header and module warning", .serialized, .scratchDefaults)
struct LayoutBarItemInspectorHeaderTests {
    private typealias World = LayoutEditorWorld
    private static let size = CGSize(width: 268, height: 400)

    private func render(_ item: MenuBarItem, world: World) -> OffscreenRender<LayoutBarItemInspector> {
        OffscreenRender(
            LayoutBarItemInspector(item: item, section: .visible, orderedItems: [item], appState: world.appState) { _ in },
            size: Self.size
        )
    }

    private static func capture() throws -> MenuBarItemGlyphCapture {
        let context = try #require(CGContext(
            data: nil, width: 60, height: 36, bitsPerComponent: 8, bytesPerRow: 60 * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(srgbRed: 0.9, green: 0.1, blue: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 60, height: 36))
        return try MenuBarItemGlyphCapture(cgImage: #require(context.makeImage()), scale: 2)
    }

    @Test("The header shows the item's capture in place of its app icon")
    func headerUsesTheCapture() throws {
        let world = World()
        let alpha = World.item("Alpha")
        let iconOnly = try render(alpha, world: world).pixels()
        try world.appState.imageCache.setCapture(Self.capture(), for: alpha.tag)
        defer { world.appState.imageCache.removeCapture(for: alpha.tag) }
        let captured = try render(alpha, world: world).pixels()
        #expect(captured != iconOnly)
    }

    @Test("A Control Center module the inspector can hide warns that hiding turns off its System Settings switch")
    func governableModuleWarns() throws {
        let module = try #require(
            RuntimeModuleController.moduleKeysByMenuExtraTitle.keys.sorted()
                .map { World.item(MenuBarItemTag(namespace: .string("com.apple.controlcenter"), title: $0, instanceIndex: 0)) }
                .first { RuntimeModuleController.isGovernable(itemIdentifier: $0.uniqueIdentifier) },
            "some Control Center module is governable"
        )
        let app = World.item(MenuBarItemTag(namespace: .string("com.apple.controlcenter"), title: "com.apple.menuextra.thawtest", instanceIndex: 0))
        #expect(!RuntimeModuleController.isGovernable(itemIdentifier: app.uniqueIdentifier))

        let world = World()
        let warned = render(module, world: world).host.fittingSize.height
        let plain = render(app, world: world).host.fittingSize.height
        #expect(warned > plain, "the warning adds lines below the facts")
    }

    @Test("A picked image is drawn 18 points tall at its own aspect ratio, and an empty one as a square")
    func pickedImageSize() {
        #expect(ItemIconPickerView.menuBarSize(for: CGSize(width: 512, height: 256)) == CGSize(width: 32, height: 16))
        #expect(ItemIconPickerView.menuBarSize(for: CGSize(width: 9, height: 9)) == CGSize(width: 16, height: 16))
        #expect(ItemIconPickerView.menuBarSize(for: CGSize(width: 40, height: 0)) == CGSize(width: 16, height: 16))
    }
}
