//
//  WorkshopPocketTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// The Pocket over the workshop fixture with Always Hidden on and holding Delta. The tray hangs from the bar at
/// x 256 to 392, y 24 to 103: Beta at x 340 to 360 and Gamma at 360 to 384 in the row from y 28 to 58, the folded
/// Always Hidden row from y 59 to 83, and the name line under it.
@MainActor
@Suite("Workshop pocket")
struct WorkshopPocketTests {
    private typealias Fixture = WorkshopFixture
    private typealias Slot = WorkshopBar.Slot

    private static let delta = ItemsFixture.item("Delta", width: 22)
    private static let bar: [MenuBarSectionName: [MenuBarItem]] = Fixture.bar.merging([.alwaysHidden: [delta]]) { $1 }

    private static let onGamma = CGPoint(x: 365, y: 40)
    private static let onFold = CGPoint(x: 300, y: 70)

    private let content = Fixture.content(Self.bar)
    private let ids = [Fixture.alpha, Fixture.timer, Fixture.clock, Fixture.beta, Fixture.gamma, Self.delta].map { Fixture.id($0) }

    /// Where the Pocket draws each app: the bar, then each hidden section.
    private func places(_ model: WorkshopModel) -> [[String]] {
        [model.bar.entries.map(\.id)] + model.pocketSections.map { model.pocketApps(in: $0).map(\.id) }
    }

    /// Drags item from origin to point and lets go: where it was over, and the moves made.
    private func drop(
        _ item: MenuBarItem,
        from origin: WorkshopDrag.Origin,
        at point: CGPoint,
        prepare: (WorkshopModel) -> Void = { _ in /* As the Pocket opens. */ }
    ) async throws -> (WorkshopDrag.Target?, [[LayoutBatchMove]]) {
        let source = Fixture.Source(content)
        let model = source.model(style: .pocket)
        prepare(model)
        try model.drag(Fixture.app(item, in: content), from: origin, to: point)
        let target = model.drag?.target
        model.drop()
        await Fixture.turns { !source.moves.isEmpty }
        return (target, source.moves)
    }

    private func moves(_ items: [MenuBarItem], before: MenuBarItem?, in section: MenuBarSectionName) throws -> [[LayoutBatchMove]] {
        let row = try before.map { try Fixture.app($0, in: content) }
        return [IconPaneFixture.moves(IconPaneArrange.drop(items.map(Fixture.id), before: row, in: section, content: content))]
    }

    @Test("Each app is in exactly one place: Visible on the bar with no handles, each hidden section under it")
    func onePlace() async throws {
        let source = Fixture.Source(content)
        let model = source.model(style: .pocket)
        let (alpha, timer, clock, beta, gamma, delta) = (ids[0], ids[1], ids[2], ids[3], ids[4], ids[5])
        #expect(places(model) == [[alpha, timer, clock], [beta, gamma], [delta]])
        #expect(model.tray.order == [beta, gamma])
        #expect(model.bar.boundaries.isEmpty)

        model.send([try Fixture.app(Fixture.alpha, in: content)], to: .hidden)
        #expect(places(model) == [[timer, clock], [beta, gamma, alpha], [delta]])
        await Fixture.turns { !source.undos.isEmpty }

        // The Sections model draws every app on the bar and again in the library.
        let sectionsSource = Fixture.Source(content)
        let sections = sectionsSource.model()
        #expect(sections.bar.entries.count == ids.count)
        #expect(sections.libraryApps.count == ids.count)
    }

    @Test("Without Always Hidden the Pocket gathers only Hidden, and the row stays shut")
    func withoutAlwaysHidden() {
        let source = Fixture.Source()
        let model = source.model(style: .pocket)
        #expect(model.pocketSections == [.hidden])
        #expect(model.tray.zones.map(\.section) == [.hidden])
        model.toggleAlwaysHidden()
        #expect(!model.isAlwaysHiddenOpen)
    }

    @Test("From the tray onto the bar, the bar parts where the app lands")
    func ontoBar() async throws {
        let source = Fixture.Source(content)
        let model = source.model(style: .pocket)
        let timer = Fixture.id(Fixture.timer)
        try model.drag(Fixture.app(Fixture.beta, in: content), from: .library, to: CGPoint(x: 290, y: 10))
        #expect(model.drag?.gap == WorkshopBar.Gap(slot: Slot(section: .visible, before: timer), width: 20))
        model.drop()
        await Fixture.turns { !source.moves.isEmpty }
        #expect(try source.moves == moves([Fixture.beta], before: Fixture.timer, in: .visible))
    }

    @Test("From the bar into the tray, an app lands before the app it is let go on, after it on its trailing half, and at the end past the last or away from the apps")
    func intoTray() async throws {
        let gamma = Slot(section: .hidden, before: Fixture.id(Fixture.gamma))
        let (onGamma, beforeGamma) = try await drop(Fixture.alpha, from: .stage, at: Self.onGamma)
        #expect(onGamma == .collection(gamma))
        #expect(try beforeGamma == moves([Fixture.alpha], before: Fixture.gamma, in: .hidden))

        let (pastBeta, _) = try await drop(Fixture.alpha, from: .stage, at: CGPoint(x: 355, y: 40))
        #expect(pastBeta == .collection(gamma))
        let (onBeta, _) = try await drop(Fixture.alpha, from: .stage, at: CGPoint(x: 345, y: 40))
        #expect(onBeta == .collection(Slot(section: .hidden, before: Fixture.id(Fixture.beta))))
        let (pastGamma, atEnd) = try await drop(Fixture.alpha, from: .stage, at: CGPoint(x: 380, y: 40))
        #expect(pastGamma == .collection(Slot(section: .hidden, before: nil)))
        #expect(try atEnd == moves([Fixture.alpha], before: nil, in: .hidden))
        let (away, _) = try await drop(Fixture.alpha, from: .stage, at: CGPoint(x: 270, y: 40))
        #expect(away == .collection(Slot(section: .hidden, before: nil)))
    }

    @Test("A bar app over the tray leaves the bar to close up, and the tray parts where it would land")
    func barClosesUp() throws {
        let source = Fixture.Source(content)
        let model = source.model(style: .pocket)
        let (beta, gamma) = (Fixture.id(Fixture.beta), Fixture.id(Fixture.gamma))
        let resting = model.tray
        try model.drag(Fixture.app(Fixture.alpha, in: content), from: .stage, to: Self.onGamma)
        #expect(model.bar.gapMinX == nil)
        #expect(model.bar.entries.first { $0.id == Fixture.id(Fixture.alpha) }?.width == 0)
        #expect(model.tray.frame(of: beta)?.minX == resting.frame(of: beta).map { $0.minX - 30 })
        #expect(model.tray.frame(of: gamma) == resting.frame(of: gamma))
    }

    @Test("Between the sections and within one, apps keep menu bar order, and a drop back in place moves nothing")
    func betweenSections() async throws {
        let (_, toAlwaysHidden) = try await drop(Fixture.beta, from: .library, at: Self.onFold)
        #expect(try toAlwaysHidden == moves([Fixture.beta], before: nil, in: .alwaysHidden))
        let (_, reordered) = try await drop(Fixture.gamma, from: .library, at: CGPoint(x: 345, y: 40))
        #expect(try reordered == moves([Fixture.gamma], before: Fixture.beta, in: .hidden))
        let (inPlace, unmoved) = try await drop(Fixture.beta, from: .library, at: CGPoint(x: 345, y: 40))
        #expect(inPlace == .collection(Slot(section: .hidden, before: Fixture.id(Fixture.gamma))))
        #expect(unmoved.isEmpty)
    }

    @Test("Let go on the stage beside the tray, under the stage or past it, a drag moves nothing")
    func cancels() async throws {
        for point in [CGPoint(x: 200, y: 80), CGPoint(x: 290, y: 180), CGPoint(x: 500, y: 40)] {
            let (target, moves) = try await drop(Fixture.alpha, from: .stage, at: point)
            #expect(target == WorkshopDrag.Target.none, "\(point)")
            #expect(moves.isEmpty, "\(point)")
        }
        let source = Fixture.Source(content)
        let model = source.model(style: .pocket)
        try model.drag(Fixture.app(Fixture.alpha, in: content), from: .stage, to: CGPoint(x: 200, y: 80))
        #expect(model.hiding == nil)
    }

    @Test("Held on the folded Always Hidden row a drag opens it, and let go on the row its apps go there")
    func springLoaded() async throws {
        let source = Fixture.Source(content)
        let model = source.model(style: .pocket)
        #expect(!model.isAlwaysHiddenOpen)
        try model.drag(Fixture.app(Fixture.alpha, in: content), from: .stage, to: Self.onFold)
        await Fixture.turns { model.isAlwaysHiddenOpen }
        #expect(model.isAlwaysHiddenOpen)
        #expect(model.tray.order.contains(Fixture.id(Self.delta)))
        model.drop()
        await Fixture.turns { !source.moves.isEmpty }
        #expect(try source.moves == moves([Fixture.alpha], before: nil, in: .alwaysHidden))
    }

    @Test("A locked app doesn't lift, and a move the bar refuses goes back")
    func lockedAndRefused() async throws {
        let (target, moves) = try await drop(Fixture.clock, from: .stage, at: Self.onGamma)
        #expect(target == nil)
        #expect(moves.isEmpty)

        let source = Fixture.Source(content)
        source.lands = false
        let model = source.model(style: .pocket)
        try model.drag(Fixture.app(Fixture.alpha, in: content), from: .stage, to: CGPoint(x: 380, y: 40))
        model.drop()
        await Fixture.turns { !source.taps.isEmpty && model.pending.isEmpty }
        #expect(model.pending.isEmpty)
        #expect(source.taps.last == .refuse)
    }

    @Test("A drag carries the selection it starts on, from the bar and the tray together")
    func carriesSelection() throws {
        let source = Fixture.Source(content)
        let model = source.model(style: .pocket)
        let order = model.pocketOrder.map(\.id)
        model.selection.click(Fixture.id(Fixture.alpha), command: false, shift: false, in: order)
        model.selection.click(Fixture.id(Fixture.beta), command: true, shift: false, in: order)
        try model.drag(Fixture.app(Fixture.beta, in: content), from: .library, to: Self.onFold)
        #expect(model.drag?.ids == Set([Fixture.alpha, Fixture.beta].map { Fixture.id($0) }))
    }

    @Test("Thaw's icon reveals nothing in the Pocket")
    func iconInert() {
        let source = Fixture.Source(content)
        let model = source.model(style: .pocket)
        let reveal = model.reveal
        model.clickIcon(modifierFlags: [])
        model.clickIcon(modifierFlags: .option)
        #expect(model.reveal == reveal)
        #expect(model.bar.sections == [.visible])
    }

    @Test("The toolbar offers each place a chosen app can go to and isn't drawn in")
    func destinations() throws {
        let (alpha, beta, clock) = try (Fixture.app(Fixture.alpha, in: content), Fixture.app(Fixture.beta, in: content), Fixture.app(Fixture.clock, in: content))
        let offered = { (apps: [IconPaneApp], shown: [String: MenuBarSectionName]) in
            WorkshopChoice(apps: apps, sections: content.sections, shown: shown).destinations
        }
        #expect(offered([alpha], [:]) == [.hidden, .alwaysHidden])
        #expect(offered([beta], [:]) == [.visible, .alwaysHidden])
        #expect(offered([alpha, beta], [:]) == [.visible, .hidden, .alwaysHidden])
        #expect(offered([alpha], [alpha.id: .hidden]) == [.alwaysHidden])
        #expect(offered([clock], [:]).isEmpty)
    }

    @Test("A search dims what it doesn't find in the tray and moves nothing, opens a folded Always Hidden for its finds, and narrows the lists")
    func search() {
        let source = Fixture.Source(content)
        let model = source.model(style: .pocket)
        let resting = model.tray
        #expect(model.finds == nil)
        model.query = "Delta"
        #expect(model.foundCount(in: .alwaysHidden) == 1)
        #expect(model.isAlwaysHiddenOpen)
        #expect(model.tray.order == [Fixture.beta, Fixture.gamma, Self.delta].map { Fixture.id($0) })
        model.query = "Timer"
        #expect(model.tray == resting)
        #expect(!model.isAlwaysHiddenOpen)
        #expect(model.finds == [Fixture.id(Fixture.timer)])
        #expect(model.pocketApps(in: .hidden).count == 2)
        model.layout = .list
        #expect(model.pocketApps(in: .hidden).isEmpty)
        #expect(model.pocketApps(in: .alwaysHidden).isEmpty)
        model.query = ""
        #expect(!model.isAlwaysHiddenOpen)
        #expect(model.finds == nil)
        let sectionsSource = Fixture.Source(content)
        #expect(sectionsSource.model().finds == nil)
    }

    @Test("The bar and the tray dim an app a search doesn't find, a hidden one on the bar further, and draw a carried one not at all")
    func dimming() {
        #expect(WorkshopBar.opacity(width: 20, isFound: nil) == 1)
        #expect(WorkshopBar.opacity(width: 20, isFound: true) == 1)
        #expect(WorkshopBar.opacity(width: 20, isFound: false) == 0.35)
        #expect(WorkshopBar.opacity(width: 20, veil: 0.55, isFound: false) == 0.55 * 0.35)
        #expect(WorkshopBar.opacity(width: 0, isFound: true) == 0)
    }

    @Test("Folded under a search, Always Hidden stays folded until the search changes; opened, it stays open")
    func fold() {
        var fold = WorkshopFold()
        #expect(!fold.isOpen(query: "", finds: 0))
        #expect(fold.isOpen(query: "Del", finds: 1))
        #expect(!fold.isOpen(query: "Del", finds: 0))
        fold.toggle(query: "Del", finds: 1)
        #expect(!fold.isOpen(query: "Del", finds: 1))
        #expect(fold.isOpen(query: "Delt", finds: 1))
        fold.toggle(query: "", finds: 0)
        #expect(fold.isOpen(query: "", finds: 0))
        fold.toggle(query: "", finds: 0)
        #expect(!fold.isOpen(query: "", finds: 0))
    }

    @Test("As lists, a drop lands before the row it is on, after it on its lower half, and at the end elsewhere in the list")
    func lists() async throws {
        let laidOut = { (model: WorkshopModel) in
            model.layout = .list
            model.place(.hidden, at: CGRect(x: 0, y: 200, width: 400, height: 100))
            model.place(cell: Fixture.id(Fixture.beta), in: .hidden, at: CGRect(x: 0, y: 240, width: 400, height: 28))
            model.place(cell: Fixture.id(Fixture.gamma), in: .hidden, at: CGRect(x: 0, y: 268, width: 400, height: 28))
            model.place(.alwaysHidden, at: CGRect(x: 0, y: 320, width: 400, height: 30))
        }
        #expect(try await drop(Fixture.alpha, from: .stage, at: CGPoint(x: 100, y: 245), prepare: laidOut).0 == .collection(Slot(section: .hidden, before: Fixture.id(Fixture.beta))))
        #expect(try await drop(Fixture.alpha, from: .stage, at: CGPoint(x: 100, y: 260), prepare: laidOut).0 == .collection(Slot(section: .hidden, before: Fixture.id(Fixture.gamma))))
        #expect(try await drop(Fixture.alpha, from: .stage, at: CGPoint(x: 100, y: 210), prepare: laidOut).0 == .collection(Slot(section: .hidden, before: nil)))
        let (toAlwaysHidden, moved) = try await drop(Fixture.alpha, from: .stage, at: CGPoint(x: 100, y: 330), prepare: laidOut)
        #expect(toAlwaysHidden == .collection(Slot(section: .alwaysHidden, before: nil)))
        #expect(try moved == moves([Fixture.alpha], before: nil, in: .alwaysHidden))
        #expect(try await drop(Fixture.alpha, from: .stage, at: Self.onGamma, prepare: laidOut).0 == WorkshopDrag.Target.none)
    }

    @Test("Switching models keeps the selection and the search, and is remembered")
    func switching() {
        let source = Fixture.Source(content)
        let model = source.model(style: .pocket)
        model.query = "Beta"
        model.selection.click(Fixture.id(Fixture.beta), command: false, shift: false, in: ids)
        model.choose(style: .sections)
        model.choose(style: .sections)
        #expect(model.style == .sections)
        #expect(model.query == "Beta")
        #expect(model.selection.ids == [Fixture.id(Fixture.beta)])
        #expect(source.remembered == [.sections])
    }

    @Test("The choice is kept in the defaults, and the Pocket is what opens first", .scratchDefaults)
    func remembered() {
        #expect(WorkshopStyle.current == .pocket)
        WorkshopStyle.sections.remember()
        #expect(WorkshopStyle.current == .sections)
        #expect(WorkshopStyle(stored: "unknown") == .pocket)
    }
}
