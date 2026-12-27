//
//  WorkshopModel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Observation
import ThawUI

/// What the workshop shows and changes: the pane's content, read as the pane reads it, and every move made through
/// the pane's move path, drawn in place until the bar shows it.
@Observable
final class WorkshopModel {
    struct Environment {
        var source: IconPaneSource
        /// Each app's own items, by app ID, left to right.
        var items: (IconPaneContent) -> [String: [MenuBarItem]] = { content in
            Dictionary(content.apps.map { ($0.id, [$0.item]) }) { first, _ in first }
        }

        /// One undo step for moves that landed, with the moves that take them back.
        var recordUndo: ([LayoutBatchMove], [LayoutBatchMove]) -> Void = { _, _ in /* Nothing records. */ }
        /// How long a landed move is drawn by hand if the bar never shows it.
        var patience = WorkshopPending.patience
        var play: (ThawTap?) -> Void = { ThawHaptics.play($0) }
        /// The model the editor opens in, and where a switch to the other one is kept.
        var style = WorkshopStyle.sections
        var rememberStyle: (WorkshopStyle) -> Void = { _ in /* Nothing keeps it. */ }
        /// How long a drag rests on the folded Always Hidden row before the row opens.
        var springDelay = WorkshopPocket.springDelay
    }

    private(set) var content = IconPaneContent()
    private(set) var items = [String: [MenuBarItem]]()
    private(set) var widths = [String: CGFloat]()
    /// A move drawn in place changes where a chosen app is drawn, which the stage follows.
    private(set) var pending = [WorkshopPending]() {
        didSet { followSelection() }
    }

    private(set) var reveal = WorkshopStageReveal()
    private(set) var drag: WorkshopDrag?
    private(set) var handle: WorkshopHandle?
    private(set) var pointer: WorkshopPointer?
    /// Shared by the stage and the library: an app chosen in one is chosen in the other.
    var selection = WorkshopSelection() {
        didSet {
            if selection.ids != oldValue.ids {
                followSelection()
            }
        }
    }

    var filter = WorkshopFilter.all
    var query = ""
    var sort = WorkshopSort.name
    private(set) var style: WorkshopStyle
    /// How the Pocket draws its hidden apps: in the tray under the bar, or as lists under the stage.
    var layout = PanelAppListLayout.icons
    /// The text size the tray's words are drawn at, which its rows make room for.
    var textSize = ThawTextSize.default
    var fold = WorkshopFold()
    /// Laid out by the views, in the workshop's space.
    var stageFrame = CGRect.zero
    /// Where the bar's leading end is. It moves as the bar scrolls, under a drag held still as well.
    var barMinX: CGFloat = 0 {
        didSet {
            if barMinX != oldValue {
                barScrolled()
            }
        }
    }

    var barHeight: CGFloat = 24
    /// How many apps a row of the library holds.
    var columns = 1
    /// The pointer while a handle is dragged, in the workshop's space.
    private(set) var handlePointer: CGPoint?

    @ObservationIgnored let environment: Environment
    /// Where the selection's apps were drawn when the stage last followed them.
    @ObservationIgnored private var followed = [String: MenuBarSectionName]()
    /// How far the pointer has moved since a handle drag began, and where the bar's leading end was then.
    @ObservationIgnored private var handleGrip = (translation: CGFloat(0), barMinX: CGFloat(0))
    @ObservationIgnored private var landed = Set<String>()
    @ObservationIgnored private var dragTaps = LayoutDragTaps()
    /// Where the Pocket's lists and their apps are, in the workshop's space, as the views lay them out.
    @ObservationIgnored var dropAreas = [MenuBarSectionName: CGRect]()
    @ObservationIgnored var cellFrames = [MenuBarSectionName: [String: CGRect]]()
    /// Opens the folded Always Hidden row under a drag that rests on it.
    @ObservationIgnored var spring: Task<Void, Never>?
    @ObservationIgnored private lazy var feed = IconPaneFeed(read: environment.source.content) { [weak self] in
        self?.show($0)
    }

    init(environment: Environment) {
        self.environment = environment
        style = environment.style
    }

    func start() {
        feed.start()
    }

    /// Also lets go of a drag whose gesture ended with the view, so no ghost is left behind.
    func stop() {
        feed.stop()
        landed = []
        pending = []
        drag = nil
        spring?.cancel()
        handle = nil
        handlePointer = nil
    }

    func show(_ content: IconPaneContent) {
        var content = content
        content.apps = content.apps.filter { Self.isApp($0.item) }
        let previous = self.content
        let shown = pending.filter { landed.contains($0.app) && $0.isShown(in: content, after: previous) }
        let items = environment.items(content)
        withThawAnimation(ThawMotion.settle) {
            self.content = content
            self.items = items
            widths = Dictionary(content.apps.map { ($0.id, WorkshopBar.width(of: items[$0.id] ?? [$0.item])) }) { first, _ in first }
            pending.removeAll(where: shown.contains)
            selection.keep(only: Set(content.apps.map(\.id)))
            if let section = filter.section, !content.sections.contains(section) {
                filter = .all
            }
        }
        landed.subtract(shown.map(\.app))
        followSelection()
    }
}

extension WorkshopModel {
    // MARK: The stage and the library together

    /// Whether id lights up in place for the app the pointer is on in the other view. Nothing lights mid-drag.
    func isLit(_ id: String, in place: WorkshopPointer.Place) -> Bool {
        drag == nil && handle == nil && pointer?.lights(id, in: place) == true
    }

    func pointerEntered(_ id: String, in place: WorkshopPointer.Place) {
        pointer = WorkshopPointer(app: id, place: place)
    }

    func pointerLeft(_ id: String, in place: WorkshopPointer.Place) {
        pointer = pointer?.leaving(id, in: place)
    }

    /// A right click on an app in the library, or anywhere in the Pocket, that isn't chosen chooses it, as Finder
    /// does, so its menu acts on it.
    func secondaryClick() {
        guard let pointer, !selection.contains(pointer.app) else { return }
        let choosable = switch style {
        case .sections: pointer.place == .library
        case .pocket: app(pointer.app)?.item.isControlItem != true
        }
        guard choosable else { return }
        selection.click(pointer.app, command: false, shift: false, in: libraryApps.map(\.id))
    }

    /// Opens the stage as far as the selection's apps need, when they or where they are drawn changed, so a reveal
    /// the person undid stays undone until then.
    private func followSelection() {
        let sections = shownSections.filter { selection.contains($0.key) }
        guard sections != followed else { return }
        followed = sections
        withThawAnimation(ThawMotion.settle) {
            reveal.follow(Set(sections.values))
        }
    }

    // MARK: Changes

    /// A click on Thaw's icon in the picture, read as the real icon reads one. The Pocket's bar has nothing to reveal.
    func clickIcon(modifierFlags: NSEvent.ModifierFlags) {
        guard style == .sections else { return }
        let intent = WorkshopReveal.intent(modifierFlags: modifierFlags, alwaysHiddenEnabled: alwaysHiddenEnabled)
        let next = reveal.shown.after(intent)
        guard next != reveal.shown else { return }
        choose(next)
    }

    /// Switches the editor's model, keeping the selection and the search, and remembers the choice.
    func choose(style new: WorkshopStyle) {
        guard new != style else { return }
        environment.rememberStyle(new)
        withThawAnimation(ThawMotion.settle) {
            style = new
        }
    }

    /// How much of the bar to show, as the person chose it.
    func choose(_ shown: WorkshopReveal) {
        withThawAnimation(ThawMotion.settle) {
            reveal.choose(shown)
        }
    }

    /// Sends apps to section, as the strip, the keyboard and VoiceOver do.
    func send(_ apps: [IconPaneApp], to section: MenuBarSectionName) {
        run(WorkshopChange.send(apps, to: section, in: content))
    }

    /// Delete: the chosen Visible apps go to Hidden.
    func hideChosen() {
        send(chosen.filter { $0.section == .visible }, to: .hidden)
    }

    /// Moves boundary one app along, as VoiceOver adjusts a handle: toward the trailing end for a positive step.
    func nudge(_ boundary: WorkshopBar.Boundary, by step: Int) {
        guard drag == nil, handle == nil else { return }
        var handle = WorkshopHandle(boundary: boundary, bar: bar, content: content)
        guard let x = handle.nudge(by: step) else { return }
        _ = handle.drag(to: x, at: .now)
        run(handle.change(in: content))
    }

    /// A click on a handle's edge goes to the app under it, as it would without the handle.
    func clickBar(at x: CGFloat, modifierFlags: NSEvent.ModifierFlags) {
        let bar = bar
        guard let entry = bar.entry(at: x), let app = app(entry.id) else { return }
        if app.item.isControlItem {
            clickIcon(modifierFlags: modifierFlags)
        } else {
            let order = bar.entries.map(\.id)
            selection.click(app.id, command: modifierFlags.contains(.command), shift: modifierFlags.contains(.shift), in: order)
        }
    }

    /// Runs change through the pane's move path. What lands becomes one undo step; what the bar refuses goes back.
    func run(_ change: WorkshopChange?) {
        guard let change, case let .move(moves, names) = change.command else { return }
        let before = content.snapshot
        let replaced = change.pending.map(\.app)
        withThawAnimation(ThawMotion.settle) {
            pending.removeAll { replaced.contains($0.app) }
            pending.append(contentsOf: change.pending)
        }
        let environment = environment
        Task { [weak self] in
            let landed = await environment.source.move(moves, names)
            self?.moved(change.pending, landed: landed, before: before)
        }
    }

    private func moved(_ drops: [WorkshopPending], landed moves: [LayoutBatchMove], before: LayoutBatchMoveSnapshot) {
        guard !moves.isEmpty else {
            environment.play(.refuse)
            withThawAnimation(ThawMotion.settle) {
                pending.removeAll(where: drops.contains)
            }
            return
        }
        environment.recordUndo(moves, IconPaneUndo.restoring(Set(moves.flatMap(\.itemIDs)), in: before))
        landed.formUnion(drops.map(\.app))
        let patience = environment.patience
        Task { [weak self] in
            try? await Task.sleep(for: patience)
            withThawAnimation(ThawMotion.settle) {
                self?.pending.removeAll(where: drops.contains)
            }
        }
    }

    // MARK: Dragging apps

    /// A drag from the stage carries its one app; one from the library carries the selection it starts on.
    func drag(_ app: IconPaneApp, from origin: WorkshopDrag.Origin, to location: CGPoint) {
        if drag == nil {
            begin(app, from: origin, at: location)
        }
        guard var drag else { return }
        drag.location = location
        let target = switch style {
        case .sections: WorkshopDrag.target(at: location, stage: stageFrame, barHeight: barHeight, barMinX: barMinX, bar: bar, origin: drag.origin)
        case .pocket: pocketTarget(at: location, carried: drag.ids)
        }
        guard target != drag.target else {
            self.drag = drag
            return
        }
        drag.target = target
        springOpen(under: target)
        if let section = WorkshopDrag.section(of: target) {
            environment.play(dragTaps.enter(section, accepts: drag.accepts(target), at: .now))
        }
        withThawAnimation(ThawMotion.interactive) {
            self.drag = drag
        }
    }

    /// In the Pocket, as in the library, a drag carries the selection it starts on, from the bar, the tray or a list.
    private func begin(_ app: IconPaneApp, from origin: WorkshopDrag.Origin, at location: CGPoint) {
        let apps: [IconPaneApp]
        if origin == .library || style == .pocket {
            let shown = style == .pocket ? pocketOrder : libraryApps
            if !selection.contains(app.id) {
                selection.click(app.id, command: false, shift: false, in: shown.map(\.id))
            }
            apps = selection.carried(by: app, in: shown)
        } else {
            apps = app.isLocked ? [] : [app]
        }
        guard !apps.isEmpty else { return }
        let ids = Set(apps.map(\.id))
        let isPocket = style == .pocket
        dragTaps = LayoutDragTaps(startingIn: origin == .stage || isPocket ? app.section : nil)
        drag = WorkshopDrag(
            apps: apps,
            origin: origin,
            home: origin == .stage || (isPocket && apps.count == 1) ? WorkshopBar.slot(of: app.id, in: rows, carried: ids) : nil,
            width: apps.reduce(0) { $0 + (widths[$1.id] ?? WorkshopBar.fallbackWidth) },
            location: location
        )
    }

    /// Lets go: the apps land where the bar made room, or go back.
    func drop() {
        spring?.cancel()
        guard let drag else { return }
        let change = drag.change(in: content)
        if change != nil || drag.target != .none {
            environment.play(dragTaps.release(accepted: change != nil))
        }
        withThawAnimation(ThawMotion.interactive) {
            self.drag = nil
            run(change)
        }
    }

    /// A drag held still while the bar scrolls under it lands where the pointer is now over the bar.
    private func barScrolled() {
        if let drag, let app = drag.apps.first {
            self.drag(app, from: drag.origin, to: drag.location)
        }
        if handle != nil {
            moveHandle()
        }
    }

    // MARK: Dragging a handle

    /// The boundary follows the pointer, by translation from where the drag began, and with the bar as it scrolls.
    func dragHandle(_ boundary: WorkshopBar.Boundary, by translation: CGFloat, at location: CGPoint? = nil) {
        if handle == nil {
            handle = WorkshopHandle(boundary: boundary, bar: bar, content: content)
            handleGrip.barMinX = barMinX
        }
        handleGrip.translation = translation
        handlePointer = location
        moveHandle()
    }

    private func moveHandle() {
        guard var handle else { return }
        let tap = handle.drag(to: handle.start + handleGrip.translation + handleGrip.barMinX - barMinX, at: .now)
        environment.play(tap)
        withThawAnimation(ThawMotion.interactive) {
            self.handle = handle
        }
    }

    /// Lets go of the handle: every app it moved goes in one move, so one undo takes it back.
    func releaseHandle() {
        guard let handle else { return }
        let change = handle.change(in: content)
        if change != nil {
            environment.play(.land)
        }
        handlePointer = nil
        withThawAnimation(ThawMotion.interactive) {
            self.handle = nil
            run(change)
        }
    }
}
