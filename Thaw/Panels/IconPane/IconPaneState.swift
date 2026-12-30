//
//  IconPaneState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Observation
import ThawUI

/// What the pane shows and where it is while it's open.
@Observable
final class IconPaneState {
    var focus: IconPaneTarget?
    var page: IconPanePage?
    var optionDown = false
    /// Whether the pane's window takes the keys, which the sidebar's search field shows with an insertion point.
    var isKey = false
    /// The refusal already showing when the pane opened, which belongs to whatever posted it.
    var openedRefusalID: UUID?
    /// Where the pane opened, and so the height it can take; the app list grows into it.
    var frame: PanelFrame?
    private(set) var content = IconPaneContent()
    /// What's typed to filter the apps.
    private(set) var query = "" {
        didSet { returnRefusal.clear() }
    }

    /// Return in the sidebar's search, with nothing to open.
    let returnRefusal = ReturnRefusal()
    let pointerRest = PointerRest()
    /// The content as the pane lists it: with a query, only the apps that match. The keys and the selection go by it.
    private(set) var shown = IconPaneContent()
    /// The apps selected in the list, by Layout's rules: ⌘ adds or removes and ⇧ extends; the arrow keys select the
    /// app they land on.
    private(set) var selection = LayoutSelection()
    /// The layout chosen in the pane, nil until one is.
    private var chosenLayout: PanelAppListLayout?
    private(set) var isPinned = false
    private(set) var folds = PanelFolds<IconPaneCard>()
    /// Whether a drag of apps is under way, which opens a place to drop in each empty card.
    private(set) var isDragging = false
    /// The apps the drag under way carries.
    private(set) var draggedIDs = [String]()
    /// The last move made in the pane, which it offers to undo until the offer runs out, the next move replaces it
    /// or the pane closes.
    private(set) var undo: IconPaneUndo?
    /// Counts moves and closes, so a move that lands after a later one, or after the pane closed, offers nothing.
    @ObservationIgnored private var moves = 0
    @ObservationIgnored private var undoExpiry: Task<Void, Never>?
    /// The sidebar's More button and Profiles row, which their menus open under.
    @ObservationIgnored weak var moreAnchor: NSView?
    @ObservationIgnored weak var profilesAnchor: NSView?

    var room: CGFloat? {
        frame?.room
    }

    /// The chosen layout, or until one is, icons in a sidebar, which has room for them, and a list under the icon.
    var appListLayout: PanelAppListLayout {
        chosenLayout ?? (frame?.placement == .sidebar ? .icons : .list)
    }

    /// The layout the apps show in now.
    var shownLayout: PanelAppListLayout {
        appListLayout.shown(inSidebar: frame?.placement == .sidebar, query: query)
    }

    /// The icon layout's grid where the pane opened, its cells at textSize.
    func iconGrid(textSize: ThawTextSize) -> PanelIconGrid {
        PanelIconGrid.placed(frame?.placement ?? .underIcon, textSize: textSize)
    }

    /// The sidebar's cards folded now, or nil under the icon, where the pane has no cards.
    var foldedCards: Set<IconPaneCard>? {
        frame?.placement == .sidebar ? folded : nil
    }

    private var folded: Set<IconPaneCard> {
        Set(IconPaneCard.allCases.filter(folds.isFolded))
    }

    func reset(openedRefusalID: UUID? = nil) {
        focus = nil
        page = nil
        optionDown = false
        selection.clear()
        filter("")
        endDrag(landedIn: nil)
        self.openedRefusalID = openedRefusalID
        moves += 1
        withdrawUndo()
    }

    /// A move begins: the last one's undo goes. Returns the number its own undo is offered under.
    func startMove() -> Int {
        moves += 1
        withdrawUndo()
        return moves
    }

    /// Offers undo for move number until lifetime runs out, unless another move or a close came first.
    func offer(_ undo: IconPaneUndo?, forMove number: Int, lifetime: Duration = IconPaneUndo.lifetime) {
        guard number == moves, let undo else { return }
        self.undo = undo
        undoExpiry = Task { [weak self] in
            try? await Task.sleep(for: lifetime)
            guard !Task.isCancelled, self?.undo?.id == undo.id else { return }
            self?.withdrawUndo()
        }
    }

    /// Returns the undo on offer and withdraws it.
    func takeUndo() -> IconPaneUndo? {
        defer { withdrawUndo() }
        return undo
    }

    private func withdrawUndo() {
        undo = nil
        undoExpiry?.cancel()
        undoExpiry = nil
    }

    /// The refusal to show: one posted while the pane is open.
    nonisolated static func shownRefusal(_ refusal: LayoutBarFeedbackCenter.Refusal?, openedWith id: UUID?) -> LayoutBarFeedbackCenter.Refusal? {
        refusal?.id == id ? nil : refusal
    }

    /// Takes content read again. Apps that left the list they were selected in leave the selection, as in Layout.
    func show(_ content: IconPaneContent) {
        guard content != self.content else { return }
        self.content = content
        refilter()
    }

    /// Filters the apps by query. Those it hides leave the selection and the keyboard, so nothing acts on an app
    /// out of sight.
    func filter(_ query: String) {
        guard query != self.query else { return }
        self.query = query
        refilter()
    }

    private func refilter() {
        var shown = content
        shown.apps = IconPaneFilter.apps(matching: query, in: content)
        if !query.isEmpty {
            shown.badges = [:]
        }
        if !query.isEmpty, frame?.placement == .sidebar {
            // A card with no match would only say where to drag apps.
            shown.sections = shown.sections.filter { !shown.apps(in: $0).isEmpty }
        }
        self.shown = shown
        folds.filter(matches: query.isEmpty ? nil : Set(shown.apps.map { IconPaneCard($0.section) }))
        if case let .app(id)? = focus, !shown.apps.contains(where: { $0.id == id }) {
            focus = nil
        }
        if case let .attention(id)? = focus, !shown.appsNeedingAttention.contains(where: { $0.id == id }) {
            focus = nil
        }
        var kept = selection
        for section in MenuBarSectionName.allCases {
            kept.retain(units(in: section), in: section)
        }
        if kept != selection {
            selection = kept
        }
        keepFocusInBar()
    }

    /// The apps selected, top to bottom, which the sidebar's bar acts on.
    var selectedApps: [IconPaneApp] {
        IconPaneArrange.selected(selection, in: shown)
    }

    /// The sidebar's bar trades its buttons as a selection comes and goes, and as a move changes where the selection
    /// can go. The keyboard on a button that went moves to the bar's first.
    private func keepFocusInBar() {
        guard let focus, foldedCards != nil else { return }
        switch focus {
        case .layoutSwitch, .settings, .more, .pin, .destination, .deselectAll:
            let bar = IconPaneKeys.barTargets(content: shown, selection: selection)
            if !bar.contains(focus) {
                self.focus = bar.first
            }
        default:
            break
        }
    }

    /// Selects by a click on an app. The pointer takes over from the arrow keys, so the focus ring goes.
    func click(_ app: IconPaneApp, kind: LayoutSelection.Click) {
        selection.click(app.id, in: app.section, units: units(in: app.section), kind: kind)
        focus = nil
    }

    /// A click on an app as the pane takes it: a plain one opens the app's item, as a click on the item in the menu
    /// bar does, and clears the selection; ⌘ and ⇧ select by Layout's rules. Returns the command to run, if any.
    func press(_ app: IconPaneApp, kind: LayoutSelection.Click) -> IconPaneCommand? {
        guard kind == .replace else {
            click(app, kind: kind)
            return nil
        }
        selection.clear()
        focus = nil
        return .openItem(app.item)
    }

    /// The arrow keys landing on an app: it is focused, and selected alone or added to the run from the anchor.
    func select(_ id: String, extending: Bool) {
        guard let app = shown.apps.first(where: { $0.id == id }) else { return }
        selection.click(id, in: app.section, units: units(in: app.section), kind: extending ? .extend : .replace)
        focus = .app(id)
    }

    func clearSelection() {
        selection.clear()
        if case .app = focus {
            focus = nil
        }
        keepFocusInBar()
    }

    /// Loads the last chosen layout, the pin and the sidebar's folds.
    func loadPreferences() {
        chosenLayout = Defaults.string(forKey: .iconPaneAppListLayout).flatMap(PanelAppListLayout.init(rawValue:))
        isPinned = Defaults.bool(forKey: .iconPanePinned)
        folds = PanelFolds(stored: Defaults.string(forKey: .iconPaneFoldedCards))
    }

    /// Folds a card or opens it, and keeps that for the next open.
    func toggleFold(_ card: IconPaneCard) {
        folds.toggle(card)
        Defaults.set(folds.stored, forKey: .iconPaneFoldedCards)
        if folds.isFolded(card) {
            hideRows(of: card)
        }
    }

    /// A folded card's apps leave the selection, and the keyboard, if it was inside, goes to the card's header.
    private func hideRows(of card: IconPaneCard) {
        selection.retain([], in: card.section)
        keepFocusInBar()
        if let focus, !IconPaneKeys.targets(content: shown, page: page, folded: folded, selection: selection).contains(focus) {
            self.focus = .card(card)
        }
    }

    /// A drag of apps began: each empty card opens a place to drop.
    func beginDrag(_ ids: [String]) {
        isDragging = true
        draggedIDs = ids
    }

    /// Opens a folded card the drag rests on until the drag ends.
    func holdOpenForDrag(_ card: IconPaneCard) {
        guard isDragging else { return }
        _ = folds.holdForDrag(card)
    }

    /// Whether the drag under way could land in section: not when its apps are ones macOS keeps in place.
    func takesDrag(in section: MenuBarSectionName) -> Bool {
        isDragging && IconPaneArrange.drop(draggedIDs, before: nil, in: section, content: shown) != nil
    }

    /// The drag ended, dropping its apps in card or nowhere. A card it held open stays open, for the next open too,
    /// when the apps landed there, and folds again otherwise.
    func endDrag(landedIn card: IconPaneCard?) {
        guard isDragging else { return }
        isDragging = false
        draggedIDs = []
        guard let held = folds.heldForDrag else { return }
        folds.endDrag(landedIn: card)
        if folds.isFolded(held) {
            hideRows(of: held)
        } else {
            Defaults.set(folds.stored, forKey: .iconPaneFoldedCards)
        }
    }

    func chooseAppListLayout(_ layout: PanelAppListLayout) {
        chosenLayout = layout
        Defaults.set(layout.rawValue, forKey: .iconPaneAppListLayout)
    }

    func setPinned(_ isPinned: Bool) {
        self.isPinned = isPinned
        Defaults.set(isPinned, forKey: .iconPanePinned)
    }

    /// Where Settings says the pane opens: under the icon until a sidebar is chosen.
    static func storedPlacement() -> PanelPlacement {
        Defaults.string(forKey: .iconPanePlacement).flatMap(PanelPlacement.init(rawValue:)) ?? .underIcon
    }

    private func units(in section: MenuBarSectionName) -> [LayoutSelection.Unit] {
        shown.apps(in: section).map { LayoutSelection.Unit(memberIDs: [$0.id], isSelectable: true) }
    }
}

/// Reads the pane's content when it opens and again when something read for it changes, so a pass of the view's
/// body (focus, Option, a hover) never reads the app. A read that comes out the same changes nothing on screen.
final class IconPaneFeed {
    private let read: () -> IconPaneContent
    private let show: (IconPaneContent) -> Void
    /// Bumped by each read and by stop, so a change noticed for an earlier read does nothing.
    private var generation = 0
    private var isRunning = false
    private var hasRead = false

    init(read: @escaping () -> IconPaneContent, show: @escaping (IconPaneContent) -> Void) {
        self.read = read
        self.show = show
    }

    /// The first start reads before the pane draws. Later ones let it draw what the last open read, and read
    /// right after, while its glass is still growing in.
    func start() {
        isRunning = true
        guard hasRead else {
            refresh()
            return
        }
        generation += 1
        let current = generation
        Task { @MainActor [weak self] in
            self?.changed(since: current)
        }
    }

    func stop() {
        isRunning = false
        generation += 1
    }

    private func refresh() {
        hasRead = true
        generation += 1
        let current = generation
        let content = withObservationTracking(read) { [weak self] in
            // Called as the change begins; the read waits for it to land.
            Task { @MainActor in
                self?.changed(since: current)
            }
        }
        show(content)
    }

    private func changed(since generation: Int) {
        guard isRunning, generation == self.generation else { return }
        refresh()
    }
}
