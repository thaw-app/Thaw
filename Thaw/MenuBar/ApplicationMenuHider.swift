//
//  ApplicationMenuHider.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import Observation

/// Hides the front app's menus by activating Thaw, when a revealed section needs their room or the user asks.
@MainActor
@Observable
final class ApplicationMenuHider {
    /// The live calls the hider makes, replaceable in tests.
    struct Environment {
        var activateAsRegular: @MainActor () -> Void
        var activate: @MainActor () -> Void
        var deactivateToAccessory: @MainActor () -> Void
        /// Takes Thaw out of the Dock, unless one of its windows needs it there. Leaves the focus alone.
        var restoreAccessoryPolicy: @MainActor () -> Void
        /// Closes the menus Thaw has in the menu bar, if one is open.
        var closeOwnMenus: @MainActor () -> Void
        /// Whether the Thaw Bar is showing the section, which then needs no room in the menu bar.
        var isInThawBar: @MainActor (MenuBarSection.Name) -> Bool
        /// The screen with the active menu bar, without falling back to the main screen.
        var activeMenuBarScreen: @MainActor () -> NSScreen? = { NSScreen.screenWithActiveMenuBar }
        var mainScreen: @MainActor () -> NSScreen? = { NSScreen.main }
        /// Whether the section is revealed, in the menu bar or the Thaw Bar.
        var isShown: @MainActor (MenuBarSection) -> Bool = { !$0.isHidden }
        /// The process whose menus are in the menu bar, or nil when macOS names none.
        var menuBarOwner: @MainActor () -> pid_t? = { NSWorkspace.shared.menuBarOwningApplication?.processIdentifier }
        /// Each new owner as macOS reports it. Reading the current one later could miss an owner in between.
        var menuBarOwnerChanges: @MainActor () -> AnyPublisher<pid_t?, Never> = {
            NSWorkspace.shared.publisher(for: \.menuBarOwningApplication, options: .new)
                .map { $0?.processIdentifier }
                .eraseToAnyPublisher()
        }

        var presentationMode: @MainActor (MenuBarSection, NSScreen) -> MenuBarSection.PresentationMode = {
            $0.presentationMode(on: $1)
        }

        var sleep: @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

        /// Activates and deactivates the app through its app state.
        static func live(appState: AppState) -> Self {
            let menus = ApplicationMenuTracking()
            return Self(
                activateAsRegular: { [weak appState] in appState?.activate(withPolicy: .regular) },
                activate: { [weak appState] in appState?.activate() },
                deactivateToAccessory: { [weak appState] in appState?.deactivate(withPolicy: .accessory) },
                restoreAccessoryPolicy: { [weak appState] in appState?.restoreAccessoryPolicyIfUnused() },
                closeOwnMenus: { menus.close() },
                isInThawBar: { [weak appState] name in
                    let panel = appState?.menuBarManager.thawBarPanelIfCreated
                    return panel?.presentation == .section && panel?.currentSection == name
                }
            )
        }
    }

    /// Thaw has replaced the front app's menus with its own empty menus.
    private(set) var isHidingApplicationMenus = false

    /// Manual URL/hotkey hiding must not be undone by automatic section state.
    private var isManuallyHidingApplicationMenus = false

    /// The last owner seen since this hide began. Any other app after it has its menus back.
    @ObservationIgnored
    private var ownerWhileHiding: pid_t?

    /// An app switch ended the hiding while a section was shown. Hiding again for that section would take the focus back.
    @ObservationIgnored
    private var waitsForSectionsToClose = false

    @ObservationIgnored
    private let diagLog = DiagLog(category: "MenuBarManager")

    /// Weak because AppState owns the menu bar manager that holds this hider.
    @ObservationIgnored
    private weak var appState: AppState?

    @ObservationIgnored
    private var environment: Environment?

    /// - Parameter environment: The live calls; nil wires them to appState.
    func performSetup(with appState: AppState, environment: Environment? = nil) {
        self.appState = appState
        self.environment = environment ?? .live(appState: appState)
    }

    /// What a section state change does to the menus.
    nonisolated enum Reconciliation: Equatable {
        case leaveMenus
        case showMenus
        /// Hide the menus if this shown section needs their room.
        case hideIfSectionNeedsRoom(MenuBarSectionName)
    }

    /// Restore only automatic hiding once both sections close; a shown always-hidden section wins over hidden.
    static nonisolated func reconciliation(
        isShowingHidden: Bool,
        isShowingAlwaysHidden: Bool,
        isHiding: Bool,
        isManual: Bool
    ) -> Reconciliation {
        guard isShowingHidden || isShowingAlwaysHidden else {
            return isHiding && !isManual ? .showMenus : .leaveMenus
        }
        return .hideIfSectionNeedsRoom(isShowingAlwaysHidden ? .alwaysHidden : .hidden)
    }

    /// The section a Thaw Bar check must name: the one a hide would make room for, or hidden when none
    /// needs room. A display can use the Thaw Bar for Always Hidden alone.
    static nonisolated func thawBarSection(for reconciliation: Reconciliation) -> MenuBarSectionName {
        if case let .hideIfSectionNeedsRoom(name) = reconciliation {
            return name
        }
        return .hidden
    }

    /// Follows everything that starts or ends hiding.
    func observeChanges(of sections: [MenuBarSection], into bag: inout Set<AnyCancellable>) {
        observeSectionStates(of: sections, into: &bag)
        observeMenuBarOwner(into: &bag)
    }

    /// Control state changes signal section reveals and concealment, requiring menu visibility reconciliation.
    private func observeSectionStates(of sections: [MenuBarSection], into bag: inout Set<AnyCancellable>) {
        Publishers.MergeMany(sections.map(\.controlItem.$state))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.reconcileApplicationMenuVisibility()
            }
            .store(in: &bag)
    }

    /// Follows the menu bar from Thaw to the app the user switches to.
    private func observeMenuBarOwner(into bag: inout Set<AnyCancellable>) {
        // No hop to the main queue: an owner from before a hide must not arrive during it.
        environment?.menuBarOwnerChanges()
            .sink { [weak self] owner in
                self?.menuBarOwnerChanged(to: owner)
            }
            .store(in: &bag)
    }

    /// Another app's menus are back once it owns the menu bar, so hiding is over and Thaw can leave the Dock.
    /// It counts even if Thaw never got the bar, as when macOS ignores the activation.
    func menuBarOwnerChanged(to owner: pid_t?) {
        guard isHidingApplicationMenus, let owner, owner != ownerWhileHiding else { return }
        ownerWhileHiding = owner
        guard owner != getpid() else { return }
        diagLog.info("Another app took the menu bar, so its menus show again")
        endHiding()
        waitsForSectionsToClose = isShowing(.hidden) || isShowing(.alwaysHidden)
        environment?.restoreAccessoryPolicy()
    }

    private func isShowing(_ name: MenuBarSection.Name) -> Bool {
        guard let environment, let section = appState?.menuBarManager.section(withName: name) else { return false }
        return environment.isShown(section)
    }

    private func endHiding() {
        isHidingApplicationMenus = false
        isManuallyHidingApplicationMenus = false
        ownerWhileHiding = nil
    }

    /// Do not take app menus when Thaw Bar presents elsewhere, the system hides the bar, or fullscreen/settings needs them.
    func reconcileApplicationMenuVisibility() {
        guard let appState, let environment else {
            return
        }
        let menuBarManager = appState.menuBarManager
        let isShowingHidden = isShowing(.hidden)
        let isShowingAlwaysHidden = isShowing(.alwaysHidden)
        if !isShowingHidden, !isShowingAlwaysHidden {
            waitsForSectionsToClose = false
        }

        let activeDisplayID = (environment.activeMenuBarScreen() ?? environment.mainScreen())?.displayID ?? CGMainDisplayID()
        let reconciliation = Self.reconciliation(
            isShowingHidden: isShowingHidden,
            isShowingAlwaysHidden: isShowingAlwaysHidden,
            isHiding: isHidingApplicationMenus,
            isManual: isManuallyHidingApplicationMenus
        )
        if reconciliation == .showMenus {
            // A close gives the menus back even when hiding is no longer allowed. Open Settings keeps Thaw active.
            showApplicationMenus(deactivating: !appState.navigationState.isSettingsPresented)
            return
        }
        guard
            appState.settings.hideApplicationMenus,
            !waitsForSectionsToClose,
            !menuBarManager.shouldUseThawBar(for: activeDisplayID, section: Self.thawBarSection(for: reconciliation)),
            !menuBarManager.isMenuBarHiddenBySystem,
            !appState.activeSpace.isFullscreen,
            !appState.navigationState.isSettingsPresented,
            case let .hideIfSectionNeedsRoom(shownName) = reconciliation,
            let screen = environment.activeMenuBarScreen() ?? environment.mainScreen()
        else {
            return
        }
        hideIfNeedingRoom(menuBarManager.section(withName: shownName), on: screen)
    }

    /// Hides the menus once the shown section settles, if it is shown inline and cannot fit beside them.
    @discardableResult
    func hideIfNeedingRoom(_ shownSection: MenuBarSection?, on screen: NSScreen) -> Task<Void, Never>? {
        guard let environment else {
            return nil
        }
        let displayID = screen.displayID
        return Task {
            // Let WindowServer settle the expanded section before checking its presentation mode.
            try? await environment.sleep(.milliseconds(50))
            guard
                !Task.isCancelled,
                !waitsForSectionsToClose,
                environment.activeMenuBarScreen()?.displayID == displayID,
                let shownSection,
                !environment.isInThawBar(shownSection.name)
            else {
                return
            }

            switch environment.presentationMode(shownSection, screen) {
            case .inline:
                break
            case .inlineHidingApplicationMenus, .thawBar:
                self.hideApplicationMenus()
            }
        }
    }

    /// AppKit cannot hide another app's menus; activating Thaw as regular replaces them with empty menus and briefly shows it in the Dock.
    /// - Parameter manual: true for URL/hotkey requests, preventing section state from restoring the menus.
    /// - Returns: The activation task, or nil when nothing started.
    @discardableResult
    func hideApplicationMenus(manual: Bool = false) -> Task<Void, Never>? {
        guard appState != nil, let environment else {
            diagLog.error("Error hiding application menus: Missing app state")
            return nil
        }

        if isHidingApplicationMenus {
            return nil
        }

        diagLog.info("Hiding application menus")
        isHidingApplicationMenus = true
        ownerWhileHiding = environment.menuBarOwner()
        if manual {
            isManuallyHidingApplicationMenus = true
        }

        return Task { @MainActor in
            guard isHidingApplicationMenus else { return }

            environment.activateAsRegular()

            // Retry activation after a short delay because the system can ignore the first after a policy change.
            try? await environment.sleep(.milliseconds(25))
            guard isHidingApplicationMenus else { return }
            environment.activate()
        }
    }

    /// Return to accessory policy and clear manual ownership of menu hiding.
    /// - Parameter deactivating: false keeps Thaw active for a window of its own, which returns the policy when it closes.
    func showApplicationMenus(deactivating: Bool = true) {
        guard appState != nil, let environment else {
            diagLog.error("Error showing application menus: Missing app state")
            return
        }
        diagLog.info("Showing application menus")
        if deactivating {
            environment.closeOwnMenus()
            environment.deactivateToAccessory()
        }
        endHiding()
    }

    /// Only users reach this toggle, so hiding here takes manual ownership.
    func toggleApplicationMenus() {
        if isHidingApplicationMenus {
            showApplicationMenus()
        } else {
            hideApplicationMenus(manual: true)
        }
    }
}
