//
//  PunktoModel.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Observation
import OSLog

/// An app whose menu bar items Punkto can hide.
struct HideableApp: Equatable, Identifiable {
    let bundleID: String
    let name: String
    /// One of Apple's own items that macOS keeps on the bar, which the panel lists and orders but never hides.
    var isLocked = false

    var id: String { bundleID }

    /// One of Apple's own items, such as Wi-Fi. Full hiding hides the ones macOS lets go; Native,
    /// which switches apps off, hides none.
    var isSystem: Bool { bundleID.hasPrefix(PunktoInventory.systemPrefix) }
}

/// Punkto's decisions: which apps are chosen, whether they're hidden now, and what a click does. The
/// menu bar and saved settings come in through Environment, so tests and previews run without either.
@Observable
final class PunktoModel {
    enum Status: Equatable {
        case ready
        /// This version of macOS doesn't offer the hiding Punkto uses.
        case hidingUnavailable
        /// Thaw hides items itself, so Punkto stands aside while it runs.
        case thawIsRunning
        /// Native hiding needs Control Center's app list, which the user hasn't granted.
        case needsAppListAccess
    }

    enum ClickOutcome: Equatable {
        case toggled
        case openPanel
        /// Opens the Punkto Bar, or closes it when it is open.
        case toggleBar
    }

    static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "org.thaw.punkto", category: "Punkto")

    @ObservationIgnored let environment: Environment
    /// The apps on the bar, left to right, and then the chosen ones the bar read didn't show.
    var apps: [HideableApp] = []
    /// The chosen apps left to right, as the panel last saved them.
    var hiddenOrder: [String] = []
    private(set) var hidden: Set<String>
    /// True while the user has asked to see the hidden apps.
    private(set) var isShowingHidden = false
    private(set) var status = Status.ready {
        didSet {
            guard status != oldValue else { return }
            Self.log.notice("status: \(String(describing: self.status), privacy: .public)")
        }
    }

    private(set) var listIsNarrowed = false
    /// Whether Punkto can read the menu bar's order file, which reordering needs.
    private(set) var hasLayoutTable = false
    private(set) var launchesAtLogin = false
    private(set) var checksForUpdates = false
    private(set) var rehideSeconds = 0
    var hidesOverrideIndicator = false
    private(set) var hidingMethod = PunktoHidingMethod.full
    private(set) var showsBar = false
    private(set) var iconStyle = PunktoIconStyle.dot
    /// Counts the reads of the settings, so the item redraws when the picture changes under the same style.
    private(set) var iconRevision = 0
    private(set) var hasAccessibility = true
    private(set) var accessibilityWasAsked = false
    private(set) var accessibilityIsLimited = false
    /// Set when a reorder was refused for want of the menu bar's order file, so the panel offers it.
    var reorderNeedsAccess = false
    /// The rows selected in the panel's lists, with Thaw's Layout rules: ⌘ adds or removes, ⇧ extends, a plain click selects one.
    private(set) var selection = LayoutSelection()
    /// The app the arrow keys are on, drawn with a focus ring. Nil while the pointer is in charge.
    private(set) var focusedApp: String?
    /// What Punkto last asked the kit to hide, so standing aside releases it once and then leaves the bar to Thaw.
    @ObservationIgnored private var applied: Set<String> = []
    @ObservationIgnored private var lastHideAccess: (accessibility: Bool, layout: Bool)?
    /// Counts the shows, so a timer from an earlier one doesn't hide the apps.
    @ObservationIgnored private(set) var shows = 0

    init(environment: Environment) {
        self.environment = environment
        hidden = environment.loadHidden()
    }

    /// Whether the status item should show that something is hidden.
    var isHidingSomething: Bool {
        canToggle && !isShowingHidden
    }

    /// Whether the menu bar process's last hide didn't reach the bar. Every later hide tries again.
    var hidingFailed: Bool {
        status != .hidingUnavailable && environment.hidingFailed()
    }

    /// Whether there are chosen apps to show or hide.
    var canToggle: Bool {
        status == .ready && !hidden.isEmpty
    }

    /// The apps whose Dock badges Punkto shows: the chosen apps, while Punkto is the one hiding them.
    var badgedApps: Set<String> {
        status == .ready ? hidden : []
    }

    func isHidden(_ app: HideableApp) -> Bool {
        hidden.contains(app.bundleID)
    }

    /// The panel's Visible list: running apps that aren't chosen.
    var visibleApps: [HideableApp] {
        apps.filter { !hidden.contains($0.bundleID) }
    }

    /// The panel's Hidden list: the chosen apps that have an item on the bar. A chosen app that isn't
    /// running stays chosen, so it hides when it opens, but there's nothing to list until then.
    var hiddenApps: [HideableApp] {
        // Apps the panel hasn't placed keep their place on the bar, as the Visible list does.
        let bar = Dictionary(apps.enumerated().map { ($1.bundleID, $0) }, uniquingKeysWith: { first, _ in first })
        let place = { (app: HideableApp) in self.hiddenOrder.firstIndex(of: app.bundleID) ?? Int.max }
        return apps.filter { hidden.contains($0.bundleID) }.sorted { first, second in
            place(first) != place(second)
                ? place(first) < place(second)
                : bar[first.bundleID, default: .max] < bar[second.bundleID, default: .max]
        }
    }

    /// Reads whether Punkto may hide, and applies the hiding that calls for.
    func refresh(_ reason: RefreshReason = .forced) {
        let previousStatus = status
        let previousMethod = hidingMethod
        hidingMethod = environment.hidingMethod()
        showsBar = environment.showsBar()
        iconStyle = environment.iconStyle()
        iconRevision += 1
        if !environment.hidingIsAvailable() {
            status = hidingMethod == .native ? .needsAppListAccess : .hidingUnavailable
        } else {
            status = environment.thawIsRunning() ? .thawIsRunning : .ready
        }
        // Native hides none of Apple's own items, so the ones chosen under Full are let go.
        let letsGo = hidingMethod == .native && hidden.contains { $0.hasPrefix(PunktoInventory.systemPrefix) }
        if letsGo {
            choose(hidden)
            return
        }
        let hidingIsUpToDate = reason != .forced && canKeepHiding(
            previousStatus: previousStatus,
            previousMethod: previousMethod,
            lastHideAccess: lastHideAccess,
            applied: applied
        )
        if hidingIsUpToDate {
            if reason == .activation { environment.scanForNewItems() }
            return
        }
        applyHiding()
    }

    /// Choosing the picture style asks for a picture first, when there is none yet.
    func setIconStyle(_ style: PunktoIconStyle) {
        if style == .custom, !environment.hasCustomIcon(), !environment.chooseIcon() { return }
        environment.setIconStyle(style)
        iconStyle = environment.iconStyle()
    }

    /// Picks another picture, and uses it.
    func chooseIcon() {
        guard environment.chooseIcon() else { return }
        setIconStyle(.custom)
        iconRevision += 1
    }

    /// Reads what only the panel shows. Listing the apps makes macOS load every running app's
    /// details into Punkto's memory, so it waits until the panel opens.
    func refreshPanel() async {
        hasAccessibility = environment.hasAccessibility()
        accessibilityWasAsked = environment.accessibilityWasAsked()
        accessibilityIsLimited = environment.accessibilityIsLimited()
        hiddenOrder = environment.loadHiddenOrder()
        listIsNarrowed = environment.listIsNarrowed()
        launchesAtLogin = environment.launchesAtLogin()
        checksForUpdates = environment.checksForUpdates()
        rehideSeconds = environment.loadRehideSeconds()
        hidesOverrideIndicator = environment.hidesOverrideIndicator()
        iconStyle = environment.iconStyle()
        hasLayoutTable = environment.canReorder()
        if hasLayoutTable {
            reorderNeedsAccess = false
        }
        apps = await environment.apps()
    }

    func toggleHiding() {
        isShowingHidden.toggle()
        applyHiding()
        if isShowingHidden {
            hideAgainLater()
        }
    }

    func setRehideSeconds(_ seconds: Int) {
        environment.saveRehideSeconds(seconds)
        rehideSeconds = environment.loadRehideSeconds()
    }

    /// A right or Control click, or a click with nothing to toggle, opens the panel. After a failed
    /// hide a click retries, and opens the panel, which says why, if that fails too. With the bar on,
    /// a click opens the bar, unless the hidden apps are shown, which it hides again.
    func clicked(secondary: Bool) -> ClickOutcome {
        if hidingFailed {
            refresh()
        }
        let outcome: ClickOutcome = if secondary || !canToggle || hidingFailed {
            .openPanel
        } else if showsBar, !isShowingHidden {
            .toggleBar
        } else {
            .toggled
        }
        let state = "status \(status), showing \(isShowingHidden), \(hidden.count) chosen"
        Self.log.notice("click: \(String(describing: outcome), privacy: .public); \(state, privacy: .public)")
        if outcome == .toggled {
            toggleHiding()
        }
        return outcome
    }

    /// `punkto://toggle`.
    func toggleIfPossible() {
        if canToggle {
            toggleHiding()
        }
    }

    /// Choosing an app hides it right away, even while the others are shown.
    func setHidden(_ isHidden: Bool, for app: HideableApp) {
        setHidden(isHidden, for: [app.bundleID])
    }

    /// A drop between the panel's lists: hides or shows the apps dragged, all at once.
    func setHidden(_ isHidden: Bool, for bundleIDs: [String]) {
        choose(isHidden ? hidden.union(bundleIDs) : hidden.subtracting(bundleIDs))
    }

    /// A click on a row. The pointer takes over from the arrow keys, so the focus ring goes.
    func select(_ app: HideableApp, kind: LayoutSelection.Click) {
        click(app, kind: kind)
        focusedApp = nil
    }

    func clearSelection() {
        selection.clear()
        focusedApp = nil
    }

    /// The arrow keys: the next or previous app down the panel, Visible then Hidden. With Shift the
    /// selection extends from where it started, as a ⇧-click does.
    func moveFocus(by step: Int, extending: Bool, skipping folded: Set<PunktoPanelCard> = []) {
        let order = keyboardLists(skipping: folded).flatMap(\.self)
        guard !order.isEmpty else { return }
        let current = (focusedApp ?? selection.anchor?.itemID).flatMap { id in order.firstIndex { $0.bundleID == id } }
        let next = current.map { min(max($0 + step, 0), order.count - 1) } ?? (step > 0 ? 0 : order.count - 1)
        click(order[next], kind: extending ? .extend : .replace)
        focusedApp = order[next].bundleID
    }

    /// Return or Space: the selected apps, or the focused one, move to the other list.
    func moveSelectionToOtherList() {
        var moving = Set(selection.itemIDs.values.flatMap(\.self))
        if moving.isEmpty, let focusedApp {
            moving = [focusedApp]
        }
        guard !moving.isEmpty else { return }
        choose(hidden.subtracting(moving).union(moving.subtracting(hidden)))
    }

    /// Whether Return and Space have apps to move.
    var hasKeyboardTarget: Bool {
        !selection.isEmpty || focusedApp != nil
    }

    private func click(_ app: HideableApp, kind: LayoutSelection.Click) {
        let section: MenuBarSectionName = isHidden(app) ? .hidden : .visible
        let apps = section == .hidden ? hiddenApps : visibleApps
        selection.click(app.bundleID, in: section, units: apps.map { .init(memberIDs: [$0.bundleID], isSelectable: true) }, kind: kind)
    }

    private func choose(_ chosen: Set<String>) {
        // A locked row can't be hidden, by any path: a click, a drag or the keyboard.
        let chosen = chosen.filter(canChoose)
        guard chosen != hidden else { return }
        selection.clear()
        hidden = chosen
        environment.saveHidden(hidden)
        isShowingHidden = false
        applyHiding()
    }

    /// What a drag or a context menu on the app moves: the whole selection when the app is in it, or the app alone.
    func appsMoving(with app: HideableApp) -> [String] {
        guard selection.contains(app.bundleID) else { return [app.bundleID] }
        return selection.itemIDs.values.flatMap(\.self).sorted()
    }

    /// The panel process chose other apps: hides them, the same as choosing one here. They are read
    /// from the saved settings, never from the signal, which any process can send.
    func choicesChanged() {
        hidden = environment.loadHidden().filter(canChoose)
        isShowingHidden = false
        applyHiding()
    }

    func setLaunchesAtLogin(_ isOn: Bool) {
        environment.setLaunchesAtLogin(isOn)
        launchesAtLogin = environment.launchesAtLogin()
    }

    func setChecksForUpdates(_ isOn: Bool) {
        environment.setChecksForUpdates(isOn)
        checksForUpdates = environment.checksForUpdates()
    }

    func setShowsBar(_ isOn: Bool) {
        environment.setShowsBar(isOn)
        showsBar = environment.showsBar()
    }

    private func hideAgainLater() {
        shows += 1
        guard environment.loadRehideSeconds() > 0 else { return }
        countTowardHiding(show: shows)
    }
}

/// Applying the choice to the bar.
extension PunktoModel {
    private func applyHiding() {
        switch status {
        case .ready:
            let wanted = isShowingHidden ? [] : hidden
            if !wanted.isSubset(of: applied) {
                environment.rememberOrder()
            }
            let access = hidingAccess
            guard environment.hide(wanted) else {
                // `applied` stays at the last hide that worked, so the next one retries the whole change.
                Self.log.error("hiding \(wanted.count) app(s) didn't reach the bar")
                return
            }
            if !applied.isSubset(of: wanted) {
                environment.restoreOrder(applied.subtracting(wanted))
            }
            applied = wanted
            lastHideAccess = access
            // Notice, not info: info is dropped from the log store, and these are what a bug report needs.
            Self.log.notice("hiding \(wanted.count) app(s): \(wanted.sorted().joined(separator: ", "), privacy: .public)")
        case .thawIsRunning:
            // Thaw rewrites the bar's order itself while it runs.
            release()
        case .needsAppListAccess:
            if release() {
                environment.restoreOrder(nil)
            }
        case .hidingUnavailable:
            break
        }
    }
}

/// Quitting.
extension PunktoModel {
    /// Shows everything Punkto hid, before it quits. Returns whether anything was hidden. What
    /// couldn't be shown stays applied, so the next release tries again.
    @discardableResult
    func release() -> Bool {
        guard !applied.isEmpty || hidingFailed else { return false }
        if environment.hide([]) {
            applied = []
            lastHideAccess = nil
        }
        return true
    }

    /// Waits for what release() showed to be back on the bar.
    func finishReleasing() async {
        await environment.finishHiding()
    }
}
