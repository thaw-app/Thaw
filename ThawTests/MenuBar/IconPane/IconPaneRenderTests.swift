//
//  IconPaneRenderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

/// The pane drawn off screen from made-up content, read the way VoiceOver reads it.
@MainActor
@Suite("Icon pane rendering", .serialized, .scratchDefaults)
struct IconPaneRenderTests {
    private static let alpha = ItemsFixture.item("Alpha")
    private static let clock = ItemsFixture.item("Clock", tag: MenuBarItemTag(namespace: .controlCenter, title: "Clock", instanceIndex: 0))
    private static let home = IconPaneContent.Profile(id: UUID(), name: "Home", isActive: true)

    private static var content: IconPaneContent {
        let bar: [MenuBarSectionName: [MenuBarItem]] = [.visible: [clock], .hidden: [alpha], .alwaysHidden: []]
        let snapshot = LayoutBatchMoveSnapshot(sections: bar.mapValues { items in
            items.map { LayoutBatchMoveTests.entry($0.uniqueIdentifier, assignable: $0 == clock ? [.visible] : Set(MenuBarSectionName.allCases)) }
        })
        var content = IconPaneContent()
        content.sections = [.visible, .hidden, .alwaysHidden]
        content.apps = IconPaneApp.apps(in: bar, snapshot: snapshot, name: { $0[0].tag.title }, lockReason: { _, _ in "macOS keeps it" })
        content.readouts = [.init(title: "Camera in Use", device: .camera)]
        content.sectionToggles = [.init(name: .hidden, isHidden: true, isEnabled: true, shortcut: nil)]
        content.swapBar = false
        content.swapped = true
        content.zenMode = true
        content.profiles = [home]
        content.offersUpdates = true
        return content
    }

    private func render(
        state: IconPaneState = IconPaneState(),
        content: IconPaneContent = Self.content,
        refusal: LayoutBarFeedbackCenter.Refusal? = nil,
        run: @escaping (IconPaneCommand) -> Void = { _ in /* Nothing runs. */ },
        reads: (() -> Void)? = nil,
        badge: @escaping (MenuBarItem) -> String? = { _ in nil }
    ) -> OffscreenRender<IconPaneView> {
        let source = IconPaneSource(
            content: {
                reads?()
                return content
            },
            refusal: { refusal },
            perform: { _ in /* The view hands commands to run. */ },
            picture: { _, _ in AnyView(Image(systemName: "app")) },
            badge: badge
        )
        state.show(content)
        return OffscreenRender(IconPaneView(source: source, state: state, run: run), size: CGSize(width: PanelMetrics.width, height: 1000))
    }

    /// The element VoiceOver reads as name: a row's text is its value, an icon's its label.
    private static func element(_ name: String, in render: OffscreenRender<IconPaneView>) -> NSObject? {
        render.elements().first { element in
            [OffscreenAccessibility.label(of: element), OffscreenAccessibility.string("accessibilityValue", of: element)].contains(name)
        }
    }

    private static func actionNames(of element: NSObject) -> [String] {
        (OffscreenAccessibility.object("accessibilityCustomActions", of: element) as? [NSAccessibilityCustomAction] ?? []).map(\.name)
    }

    /// Every label and value VoiceOver can read in the pane.
    private static func words(_ render: OffscreenRender<IconPaneView>) -> [String] {
        render.elements().flatMap { element in
            [OffscreenAccessibility.label(of: element), OffscreenAccessibility.string("accessibilityValue", of: element)].compactMap(\.self)
        }
    }

    @Test("The pane lists the bar's apps under their sections, then its readouts, switches, tools and app commands; the swap and Zen Mode are the sidebar's")
    func drawsEveryRow() async {
        let render = render()
        _ = await render.texts(once: String(localized: "Quit \(Constants.displayName)"))
        let texts = Self.words(render)
        for expected in [
            "Camera in Use", "Clock", "Alpha",
            String(localized: "Visible"), String(localized: "Hidden"), String(localized: "Always Hidden"),
            String(localized: "Drag apps here to always hide their menu bar items."), String(localized: "Show as Icons"),
            String(localized: "Show Hidden Items"), String(localized: "Search Items…"), String(localized: "Show Swap Bar"),
            String(localized: "Profiles"), String(localized: "What’s New…"), String(localized: "Settings…"),
            String(localized: "Check for Updates…"), String(localized: "Support \(Constants.displayName)…"),
        ] {
            #expect(texts.contains { $0.contains(expected) }, "the pane shows \(expected)")
        }
        for sidebarOnly in [String(localized: "Swap Shown and Hidden Items"), String(localized: "Zen Mode")] {
            #expect(!texts.contains(sidebarOnly), "under the icon the pane leaves out \(sidebarOnly)")
        }
    }

    @Test("VoiceOver's press opens an app's item, it hears the app's moves as actions, and why a locked one stays")
    func appRowsToVoiceOver() async throws {
        var ran = [IconPaneCommand]()
        let render = render { ran.append($0) }
        await render.settle { Self.element("Alpha", in: render) != nil }
        let alpha = try #require(Self.element("Alpha", in: render))
        let alphaApp = try #require(Self.content.apps.first { $0.name == "Alpha" })
        OffscreenAccessibility.press(alpha)
        await render.settle { !ran.isEmpty }
        #expect(ran == [.openItem(alphaApp.item)])
        let actions = OffscreenAccessibility.object("accessibilityCustomActions", of: alpha) as? [NSAccessibilityCustomAction] ?? []
        #expect(actions.map(\.name) == [String(localized: "Show"), String(localized: "Move to Always Hidden")])
        _ = actions.last?.handler?()
        #expect(ran.last == IconPaneArrange.send([alphaApp], to: .alwaysHidden))
        let clock = try #require(Self.element("Clock", in: render))
        #expect(OffscreenAccessibility.string("accessibilityHelp", of: clock) == "macOS keeps it")
    }

    @Test("An app's context menu opens its item first, then holds its moves and the steps along its list")
    func contextMenu() async throws {
        var ran = [IconPaneCommand]()
        let render = render { ran.append($0) }
        await render.settle { Self.element("Alpha", in: render) != nil }
        let menu = try render.contextMenu(over: #require(Self.element("Alpha", in: render)))
        let titles = ["Open", "", "Show", "Move to Always Hidden", "", "Move Up", "Move Down"]
        #expect(menu.items.map(\.title) == titles.map { $0.isEmpty ? "" : String(localized: String.LocalizationValue($0)) })
        try menu.choose(String(localized: "Open"))
        try menu.choose(String(localized: "Show"))
        let alpha = try #require(Self.content.apps.first { $0.name == "Alpha" })
        #expect(ran == [.openItem(alpha.item)] + [IconPaneArrange.send([alpha], to: .visible)].compactMap(\.self))
    }

    @Test("The switch shows the apps as icons, keeps the choice, and VoiceOver still finds each app")
    func iconLayout() async throws {
        let state = IconPaneState()
        let render = render(state: state)
        _ = await render.texts(once: String(localized: "Show as Icons"))
        try render.press(String(localized: "Show as Icons"))
        await render.settle { state.appListLayout == .icons && Self.element("Alpha", in: render).map(OffscreenAccessibility.role(of:)) == .button }
        #expect(Defaults.string(forKey: .iconPaneAppListLayout) == PanelAppListLayout.icons.rawValue)
        let alpha = try #require(Self.element("Alpha", in: render))
        #expect(Self.actionNames(of: alpha).contains(String(localized: "Move to Always Hidden")))
        #expect(render.texts().contains(String(localized: "Show as List")))
    }

    @Test("A hidden app's Dock badge shows on its row and its icon once the Dock shows it, and VoiceOver reads it as the value")
    func dockBadge() async {
        let world = LayoutEditorWorld()
        let (badges, _) = HiddenAppBadgesTests.monitor(HiddenAppBadgesTests.Dock(), in: world)
        let state = IconPaneState()
        let content = IconPaneFixture.content([.visible: [ItemsFixture.item("Mail")], .hidden: [ItemsFixture.item("Telegram")]])
        let render = render(state: state, content: content, badge: badges.label(for:))
        let value = { (name: String) in Self.element(name, in: render).flatMap { OffscreenAccessibility.string("accessibilityValue", of: $0) } }
        await render.settle { Self.element("Telegram", in: render) != nil }
        await badges.refresh()
        for (layout, toggle) in [(PanelAppListLayout.list, "Show as Icons"), (.icons, "Show as List")] {
            state.chooseAppListLayout(layout)
            await render.settle { render.texts().contains(String(localized: String.LocalizationValue(toggle))) && value("Telegram") != nil }
            #expect(value("Telegram") == "3", "as \(layout)")
            #expect(value("Mail") == nil, "as \(layout)")
        }
    }

    @Test("The view never reads the content source: focus, Option and the selection redraw from what the pane already holds")
    func bodyReadsNothing() async throws {
        var reads = 0
        let state = IconPaneState()
        let render = render(state: state, reads: { reads += 1 })
        _ = await render.texts(once: "Alpha")
        let alpha = try #require(Self.content.apps.first { $0.name == "Alpha" })
        state.focus = .search
        state.optionDown = true
        state.click(alpha, kind: .replace)
        _ = await render.texts(once: String(localized: "Restart \(Constants.displayName)"))
        #expect(reads == 0)
    }

    @Test("A row's click runs its command, VoiceOver's pin is a switch that keeps the pane open, and Undo, shown with ⌘Z, takes a move back")
    func clickRuns() async throws {
        var ran = [IconPaneCommand]()
        let state = IconPaneState()
        let moved = LayoutBatchMove(itemIDs: [Self.alpha.uniqueIdentifier], section: .visible, placement: .end)
        let undo = try #require(IconPaneUndo(landed: [moved], before: Self.content.snapshot))
        state.offer(undo, forMove: state.startMove())
        let render = render(state: state) { ran.append($0) }
        #expect(await render.texts(once: undo.summary).contains("⌘Z"))
        try render.press(String(localized: "What’s New…"))
        let pin = try #require(render.elements(role: .checkBox, label: String(localized: "Keep Open")).first)
        OffscreenAccessibility.press(pin)
        try render.press(String(localized: "Undo"))
        await render.settle { ran.count == 3 }
        #expect(ran == [.whatsNew, .pin(true), .undo])
    }

    @Test("A filter shows at the top with a way to clear it, and says so when no app matches")
    func filterField() async throws {
        let state = IconPaneState()
        let render = render(state: state)
        state.filter("zzzz")
        let texts = await render.texts(once: String(localized: "No apps match"))
        #expect(texts.contains(String(localized: "No apps match")))
        try render.press(String(localized: "Clear filter"))
        await render.settle { state.query.isEmpty }
        #expect(state.shown.apps == Self.content.apps)
    }

    @Test("Under the icon Search stays a row, and the filter shows only while something is typed")
    func sheetKeepsSearchRow() async {
        let state = IconPaneState()
        state.frame = PanelFrame(.underIcon, under: CGRect(x: 500, y: 800, width: 24, height: 24), in: CGRect(x: 0, y: 0, width: 1000, height: 800), width: PanelMetrics.width)
        let render = render(state: state)
        let search = String(localized: "Search Items…")
        let filter = String(localized: "Filter items")
        let labelled = { (label: String) in render.elements().filter { OffscreenAccessibility.label(of: $0) == label } }
        await render.settle { !labelled(search).isEmpty }
        #expect(labelled(search).allSatisfy { OffscreenAccessibility.role(of: $0) == .button })
        #expect(labelled(filter).isEmpty)
        state.filter("al")
        await render.settle { !labelled(filter).isEmpty }
        #expect(labelled(filter).count == 1 && render.elements(role: .button, label: search).count == 1)
    }

    @Test("Profiles open as a page with a way back, and a refusal shows above the apps")
    func profilesPageAndRefusal() async {
        let state = IconPaneState()
        state.page = .profiles
        let page = await render(state: state).texts(once: "Home")
        #expect(page.contains("Home"))
        #expect(page.contains(String(localized: "Back")))
        #expect(!page.contains { $0.contains("Alpha") })

        let refusal = LayoutBarFeedbackCenter.Refusal(title: "Alpha couldn’t move", message: "Try again.")
        let main = await render(refusal: refusal).texts(once: "Alpha couldn’t move")
        #expect(main.contains { $0.contains("Alpha couldn’t move") })
    }
}
