//
//  SettingsLink+LayoutMirror.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Observation

/// Answers what the app last sent about the sections, for the settings process, which has no section engine.
@MainActor
@Observable
final class MirroredSectionController: ReadOnlySectionControlling {
    var sections = LayoutState.Sections() {
        didSet { received.insert(.sections) }
    }

    var items = LayoutState.Items() {
        didSet {
            received.insert(.items)
            itemsChanged(items)
        }
    }

    var conditions = LayoutState.Conditions() {
        didSet { received.insert(.conditions) }
    }

    /// Copies what the page reads from other models.
    @ObservationIgnored var itemsChanged: (LayoutState.Items) -> Void = { _ in /* Set by the mirror. */ }
    private var received = Set<Part>()

    private enum Part: CaseIterable {
        case sections, items, conditions
    }

    /// Whether the app has said enough for the page to draw the bars. Until then they would look empty.
    var isReady: Bool {
        received.count == Part.allCases.count
    }

    var isCapturingPictures = false
    /// Where the page's edits go.
    @ObservationIgnored let remote: LayoutRemote

    init(remote: LayoutRemote = LayoutRemote()) {
        self.remote = remote
        remote.show = { [weak self] settled in
            if let sections = settled.sections { self?.sections = sections }
            if let items = settled.items { self?.items = items }
        }
    }

    var isOperational: Bool {
        sections.isOperational
    }

    var isHidingAvailable: Bool {
        sections.isHidingAvailable
    }

    var isRestrictionApplied: Bool {
        sections.isRestrictionApplied
    }

    var revealedSection: MenuBarSectionName? {
        sections.revealed
    }

    var sectionAssignment: [String: MenuBarSectionName] {
        sections.assignment
    }

    var sectionItemOrder: [MenuBarSectionName: [String]] {
        Dictionary(uniqueKeysWithValues: MenuBarSectionName.allCases.compactMap { section in
            sections.order[section.rawValue].map { (section, $0) }
        })
    }

    var overflowHiddenIdentifiers: Set<String> {
        Set(sections.overflowHidden)
    }

    var effectivelyConcealedIdentifiers: Set<String> {
        Set(sections.concealed)
    }

    func section(for item: MenuBarItem) -> MenuBarSectionName {
        section(for: item.uniqueIdentifier)
    }

    func section(for identifier: String) -> MenuBarSectionName {
        items.places[identifier]?.section ?? authoredSection(for: identifier)
    }

    func authoredSection(for identifier: String) -> MenuBarSectionName {
        items.places[identifier]?.authored
            ?? sections.assignment[identifier]
            ?? sections.assignment[MenuBarItemTag.canonicalPersistentIdentifier(identifier)]
            ?? .visible
    }

    func isSectionHidden(_ section: MenuBarSectionName) -> Bool {
        sections.concealedSections.contains(section)
    }

    func isNativeOverflowActive(on displayID: CGDirectDisplayID) -> Bool {
        items.overflows.contains { $0.displayID == displayID && $0.isActive }
    }

    func nativeOverflowControlBounds(on displayID: CGDirectDisplayID) -> [CGRect] {
        items.overflows.first { $0.displayID == displayID }?.controlBounds ?? []
    }

    /// Nothing has changed yet. The app's next state has the answer.
    @discardableResult
    func refreshHidingAvailability() -> Bool {
        remote.send(.page(.refreshHidingAvailability))
        return false
    }

    /// Everything the bars draw from, for them to follow.
    var barContents: BarContents {
        BarContents(sections: sections, items: items, nativeHiding: conditions.nativeHiding)
    }

    struct BarContents {
        let sections: LayoutState.Sections
        let items: LayoutState.Items
        let nativeHiding: LayoutState.NativeHiding
    }

    /// In the order the app lists them, with any it doesn't list after the rest.
    func ordered(_ items: [MenuBarItem], in section: MenuBarSectionName) -> [MenuBarItem] {
        let rows = self.items.rows[section.rawValue] ?? []
        let places = Dictionary(rows.enumerated().map { ($0.element, $0.offset) }) { first, _ in first }
        return items.enumerated()
            .map { (item: $0.element, place: places[$0.element.uniqueIdentifier] ?? .max, offset: $0.offset) }
            .sorted { ($0.place, $0.offset) < ($1.place, $1.offset) }
            .map(\.item)
    }

    /// The items the engine retains are in the app's rows already.
    func snapshot(for _: String) -> MenuBarItem? {
        nil
    }

    var assignedSnapshotTags: Set<MenuBarItemTag> {
        []
    }
}

/// The settings process's side of the layout: what the app last sent, and word to the app of whether a Layout page is shown.
@MainActor
@Observable
final class LayoutStateMirror {
    let controller: MirroredSectionController

    @ObservationIgnored private weak var appState: AppState?
    @ObservationIgnored private let navigationState: AppNavigationState
    @ObservationIgnored private let feedback: LayoutBarFeedbackCenter
    /// Whether this process shows a pane itself, as in SettingsItemsMirror.
    @ObservationIgnored private let showsPane: (String) -> Bool
    @ObservationIgnored private let report: (Bool) -> Void
    @ObservationIgnored private var pageWatch: Task<Void, Never>?

    init(
        appState: AppState,
        remote: LayoutRemote = LayoutRemote(),
        showsPane: @escaping (String) -> Bool = SettingsProcessRoute.ownProcessPanes.contains,
        report: @escaping (Bool) -> Void
    ) {
        controller = MirroredSectionController(remote: remote)
        self.appState = appState
        navigationState = appState.navigationState
        feedback = appState.layoutFeedback
        self.showsPane = showsPane
        self.report = report
        controller.itemsChanged = { [weak appState, weak controller] in
            guard let appState, let controller else { return }
            if let placement = $0.newItems, placement != appState.itemManager.newItemsPlacement {
                appState.itemManager.newItemsPlacement = placement
            }
            appState.nativeOverflowPresence.refresh(displays: Set($0.overflows.map(\.displayID)), from: controller)
        }
        if showsPane(SettingsProcessRoute.layout) {
            appState.menuBarManager.sectionController = controller
            // Only a launched app sets these up, and Always Hidden reads as off without them.
            appState.menuBarManager.sections.forEach { $0.configuration = appState.settings }
        }
        // From here on nothing the page changes is saved here.
        appState.itemGroupManager.remote = remote
        appState.groupFolders.remote = remote
        appState.spacerManager.remote = remote
        appState.customItems.remote = remote
        appState.layoutHistory.remote = remote
    }

    var showsLayout: Bool {
        let pane = navigationState.settingsNavigationIdentifier
        return pane == .menuBarLayout && navigationState.isSettingsPresented && showsPane(pane.rawValue)
    }

    /// The app's hello shows the link is up. The app takes silence for no page, so only a change from that is reported.
    func startReporting() {
        guard pageWatch == nil else { return }
        pageWatch = Task { @MainActor [weak self] in
            var reported = false
            for await showsLayout in Observations({ [weak self] in self?.showsLayout }) {
                guard let self, let showsLayout else { return }
                guard showsLayout != reported else { continue }
                reported = showsLayout
                report(showsLayout)
            }
        }
    }

    func show(_ groups: LayoutState.Groups) {
        guard let appState, controller.remote.isCurrent(.groups, ran: groups.ran) else { return }
        appState.itemGroupManager.mirror(groups.groups)
        appState.groupFolders.mirror(groups.folders, in: appState)
    }

    func show(_ spacers: LayoutState.Spacers) {
        guard controller.remote.isCurrent(.spacers, ran: spacers.ran) else { return }
        appState?.spacerManager.mirror(spacers.spacers, saveFailure: spacers.saveFailure)
    }

    func show(_ customItems: LayoutState.CustomItems) {
        guard controller.remote.isCurrent(.customItems, ran: customItems.ran) else { return }
        appState?.customItems.mirror(customItems.items)
        appState?.customItems.panel.mirror(customItems.panel)
    }

    func show(_ conditions: LayoutState.Conditions) {
        controller.conditions = conditions
        guard let appState else { return }
        appState.menuBarManager.nativeAppHidingExperiment.mirror(conditions.nativeHiding)
        let itemManager = appState.itemManager
        itemManager.areControlItemsMissing = conditions.areControlItemsMissing
        itemManager.unseenHostBundleIDs = Set(conditions.unseenHosts)
        let notShown = Set(conditions.notShownOnBar)
        if itemManager.itemsNotShownOnBarTags != notShown {
            itemManager.itemsNotShownOnBarTags = notShown
        }
    }

    /// The app clears its own notice in time, which clears this one too.
    func show(_ notice: LayoutState.Notice) {
        guard notice.refusal != feedback.refusal else { return }
        if let refusal = notice.refusal {
            feedback.post(refusal)
        } else {
            feedback.clear()
        }
    }

    var feature: SettingsChildFeature {
        SettingsChildFeature(statuses: statuses, reload: Self.readSavedNames)
    }

    /// The app saves the items' names and icons, and says so as it does for any setting.
    private static func readSavedNames() {
        MenuBarItemDisplayName.clear()
        MenuBarItemCustomNamesRevision.shared.check()
        MenuBarItemIconChoices.shared.reload()
        MenuBarItemSwitchRevision.shared.bump()
    }

    private var statuses: [String: (Data) -> Void] {
        [
            SettingsItemsLink.hello: { [self] _ in startReporting() },
            LayoutSettingsLink.sections: Self.reading(LayoutState.Sections.self) { [controller] in controller.sections = $0 },
            LayoutSettingsLink.items: Self.reading(LayoutState.Items.self) { [controller] in controller.items = $0 },
            LayoutSettingsLink.conditions: Self.reading(LayoutState.Conditions.self) { [self] in show($0) },
            LayoutSettingsLink.groups: Self.reading(LayoutState.Groups.self) { [self] in show($0) },
            LayoutSettingsLink.spacers: Self.reading(LayoutState.Spacers.self) { [self] in show($0) },
            LayoutSettingsLink.customItems: Self.reading(LayoutState.CustomItems.self) { [self] in show($0) },
            LayoutSettingsLink.history: Self.reading(LayoutHistory.self) { [self] in appState?.layoutHistory.mirror($0) },
            LayoutSettingsLink.notice: Self.reading(LayoutState.Notice.self) { [self] in show($0) },
            LayoutSettingsLink.capturing: Self.reading(Bool.self) { [controller] in controller.isCapturingPictures = $0 },
            LayoutSettingsLink.edits: Self.reading(LayoutEditLink.Progress.self) { [controller] in controller.remote.take($0) },
        ]
    }

    private static func reading<Value: Decodable>(_: Value.Type, _ keep: @escaping (Value) -> Void) -> (Data) -> Void {
        { payload in SettingsLinkPayload.decode(Value.self, from: payload).map(keep) }
    }
}

extension SettingsChildFeature {
    static func layout(_ appState: AppState) -> SettingsChildFeature {
        LayoutStateMirror(appState: appState) { SettingsRemote.current?.perform(LayoutSettingsLink.listen, $0) }.feature
    }
}
