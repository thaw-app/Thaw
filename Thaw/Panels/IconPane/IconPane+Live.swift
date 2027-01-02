//
//  IconPane+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

extension IconPane {
    /// The pane for appState: it reads its rows from the app and runs its commands through IconPaneLive.perform.
    static func live(appState: AppState) -> IconPane {
        IconPane(source: IconPaneSource(
            content: { [weak appState] in
                appState.map { IconPaneLive.content(appState: $0) } ?? IconPaneContent()
            },
            refusal: { [weak appState] in
                appState?.layoutFeedback.refusal
            },
            perform: { [weak appState] command in
                guard let appState else { return }
                IconPaneLive.perform(command, appState: appState)
            },
            picture: { [weak appState] item, box in
                guard let appState else { return AnyView(EmptyView()) }
                let image = if let box {
                    MenuBarItemRowImage(item: item, columnWidth: box.width, glyphHeight: box.height, trimsPadding: true)
                } else {
                    MenuBarItemRowImage(item: item, columnWidth: PanelMetrics.chip, glyphHeight: IconPaneLive.glyphHeight)
                }
                return AnyView(image.environment(appState))
            },
            pictureSize: { [weak appState] item in
                appState.flatMap { MenuBarItemRowImage.pictureSize(of: item, appState: $0) }
            },
            badge: { [weak appState] item in
                appState?.hiddenAppBadges.label(for: item)
            },
            move: { [weak appState] moves, names in
                guard let appState else { return [] }
                return await IconPaneMove.run(moves, names: names, feedback: appState.layoutFeedback) {
                    await LayoutBatchMoveExecutor(appState: appState).run($0)
                }.value
            },
            undo: { [weak appState] restoring in
                guard let appState else { return }
                IconPaneMove.undo(restoring, feedback: appState.layoutFeedback) {
                    await LayoutBatchMoveExecutor(appState: appState).run($0)
                }
            },
            open: { [weak appState] item, display in
                guard let appState else { return }
                MenuBarSearchRecents().record(item)
                Task {
                    await appState.itemManager.activate(item: item, on: display)
                }
            }
        ))
    }
}

/// Reads the pane's content from AppState and carries out its commands.
enum IconPaneLive {
    private static let diagLog = DiagLog(category: "IconPane")

    /// A little under the bar's own glyphs, so a picture fits the row's chip column.
    static let glyphHeight: CGFloat = 16

    /// Tests pass profileManager to list profiles from a throwaway directory.
    static func content(appState: AppState, profileManager: ProfileManager? = nil) -> IconPaneContent {
        let simpleMode = appState.settings.general.simpleMode
        let profileManager = profileManager ?? appState.profileManager
        let hotkeys = appState.settings.hotkeys
        var content = IconPaneContent()
        let items = LayoutBatchMoveExecutor.editorItems(appState: appState)
        content.sections = MenuBarSectionName.allCases.filter { items[$0] != nil }
        content.snapshot = LayoutBatchMoveExecutor.snapshot(of: items, appState: appState)
        let customNames = MenuBarItemDisplayName.customNames()
        content.apps = apps(items, snapshot: content.snapshot, customNames: customNames, appState: appState)
        content.itemNames = itemNames(items, customNames: customNames)
        for app in content.apps {
            content.badges[app.id] = appState.hiddenAppBadges.label(for: app.item)
        }
        if IconPaneSimpleMode.offersRecordingReadouts(simpleMode: simpleMode) {
            content.readouts = IconPaneContent.readouts(for: appState.recordingWatchManager.activity)
        }
        content.sectionToggles = [MenuBarSectionName.hidden, .alwaysHidden].compactMap { name in
            guard let section = appState.menuBarManager.section(withName: name), section.isEnabled else { return nil }
            return IconPaneContent.SectionToggle(
                name: name,
                isHidden: section.isHidden,
                isEnabled: section.isToggleEnabled,
                shortcut: section.hotkey?.keyCombination.map(shortcut)
            )
        }
        content.searchShortcut = hotkeys.hotkey(withAction: .searchMenuBarItems)?.keyCombination.map(shortcut)
        if IconPaneSimpleMode.offersSwapBar(simpleMode: simpleMode) {
            content.swapBar = appState.settings.visibility.enableSwapBar
        }
        if IconPaneSimpleMode.offersSwap(simpleMode: simpleMode) {
            content.swapped = appState.menuBarManager.swap.isSwapped
        }
        if IconPaneSimpleMode.offersZenMode(simpleMode: simpleMode) {
            content.zenMode = appState.menuBarManager.isZenModeActive
            content.zenModeCause = appState.menuBarManager.automaticZenRequests.cause
        }
        if IconPaneSimpleMode.offersProfiles(simpleMode: simpleMode), appState.profilesFeature.isOn {
            content.profiles = profileManager.profiles.map {
                IconPaneContent.Profile(id: $0.id, name: $0.name, isActive: $0.id == profileManager.activeProfileID)
            }
        }
        content.isApplyingProfile = profileManager.layoutTask != nil
        content.offersUpdates = Constants.supportsSparkleUpdates
        content.updateAvailable = content.offersUpdates && appState.updatesManager.foundUpdateVersion != nil
        return content
    }

    /// The items Layout lists, so the pane shows and moves what Layout does.
    private static func apps(
        _ items: [MenuBarSectionName: [MenuBarItem]],
        snapshot: LayoutBatchMoveSnapshot,
        customNames: [String: String],
        appState: AppState
    ) -> [IconPaneApp] {
        let systemItemHiding = appState.settings.layout.enableExperimentalSystemItemHiding
        return IconPaneApp.apps(
            in: items,
            snapshot: snapshot,
            name: { items in
                guard let first = items.first else { return "" }
                // One item keeps its own name, which may be the person's; several go by their app's.
                if items.count > 1, let owner = MenuBarItemDisplayName.ownerName(for: first) {
                    return owner
                }
                return MenuBarItemDisplayName.displayName(for: first, customNames: customNames)
            },
            lockReason: { item, section in
                if item.tag.matchesVisibleControlItem {
                    return String(localized: "\(Constants.displayName)’s own icon stays in the menu bar.")
                }
                return LayoutItemVisibility.lockReason(for: item, in: section, experimentalSystemItemHiding: systemItemHiding)
                    ?? String(localized: "macOS keeps this item in place, so it can’t be hidden.")
            }
        )
    }

    /// The names the pane's filter matches, as Search's list has them.
    private static func itemNames(_ items: [MenuBarSectionName: [MenuBarItem]], customNames: [String: String]) -> [String: IconPaneContent.ItemNames] {
        var names = [String: IconPaneContent.ItemNames]()
        for item in items.values.joined() where !item.isControlItem {
            names[item.uniqueIdentifier] = IconPaneContent.ItemNames(
                displayName: MenuBarItemDisplayName.displayName(for: item, customNames: customNames),
                ownerName: MenuBarItemDisplayName.ownerName(for: item) ?? "",
                originalName: MenuBarItemDisplayName.originalName(for: item, customNames: customNames)
            )
        }
        return names
    }

    /// A shortcut as the Hotkeys page shows it.
    private static func shortcut(_ keyCombination: KeyCombination) -> String {
        keyCombination.displayValue(spaceName: String(localized: "Space"))
    }

    static func perform(_ command: IconPaneCommand, appState: AppState, profileManager: ProfileManager? = nil) {
        switch command {
        case let .toggleSection(name):
            guard let section = appState.menuBarManager.section(withName: name), section.isToggleEnabled else { return }
            section.toggle()
        case .search:
            appState.menuBarManager.searchPanel.show()
        case let .setSwapBar(isOn):
            appState.settings.visibility.enableSwapBar = isOn
        case .toggleSwap:
            // A swap that can't start says why on screen itself, as it does from a shortcut or the swap bar.
            appState.menuBarManager.swap.toggleSwap()
        case .toggleZenMode:
            appState.menuBarManager.toggleZenMode()
        case let .applyProfile(id):
            applyProfile(id, appState: appState, profileManager: profileManager ?? appState.profileManager)
        default:
            performOutside(command, appState: appState)
        }
    }

    /// The commands that leave the pane for a window, the web or the end of the app.
    private static func performOutside(_ command: IconPaneCommand, appState: AppState) {
        switch command {
        case .whatsNew:
            NSApp.sendAction(#selector(AppDelegate.openWhatsNewWindow), to: nil, from: nil)
        case .settings:
            NSApp.sendAction(#selector(AppDelegate.openSettingsWindow), to: nil, from: nil)
        case .checkForUpdates:
            appState.updatesManager.checkForUpdates()
        case .support:
            NSWorkspace.shared.open(Constants.donateURL)
        case .quit:
            ApplicationTermination.request()
        case .restart:
            appState.restartSelf()
        default:
            break
        }
    }

    private static func applyProfile(_ id: UUID, appState: AppState, profileManager: ProfileManager) {
        guard profileManager.layoutTask == nil, id != profileManager.activeProfileID else { return }
        Task {
            // Unpinned, the pane is already closed, so a silent failure would look like success.
            // Report it the way the Profiles pane does.
            do {
                try profileManager.switchToProfile(id: id, on: appState)
            } catch {
                diagLog.error("Could not apply profile \(id) from the icon pane: \(error)")
                NSAlert(error: error).runModal()
            }
        }
    }
}

/// Runs the pane's moves one at a time on the path Layout and thaw://move-item use, announcing each as Layout does.
/// Only the first refusal is shown, and the moves after it still run. The task returns the moves that landed.
enum IconPaneMove {
    @discardableResult
    static func run(
        _ moves: [LayoutBatchMove],
        names: [String: String],
        feedback: LayoutBarFeedbackCenter,
        execute: @escaping @MainActor (LayoutBatchMove) async -> LayoutBatchMoveOutcome
    ) -> Task<[LayoutBatchMove], Never> {
        ExplicitLayoutEdit.perform {
            Task { @MainActor in
                var refusal: LayoutBarFeedbackCenter.Refusal?
                var landed = [LayoutBatchMove]()
                for move in moves {
                    let outcome = await execute(move)
                    if case .moved = outcome {
                        landed.append(move)
                        AccessibilityAnnouncements.post(LayoutSelectionModel.movedAnnouncement(count: move.itemIDs.count, to: move.section))
                    }
                    // The rows stay where they were, so the plain retry message fits.
                    refusal = refusal ?? LayoutSelectionModel.refusal(for: outcome, section: move.section, selectionRestored: true) { names[$0] }
                }
                if let refusal {
                    feedback.post(refusal)
                }
                return landed
            }
        }
    }

    /// Takes a move back as Layout's undo does: an item whose old neighbour has gone goes to the end of its old
    /// section, and the refusal says when some couldn't go back.
    @discardableResult
    static func undo(
        _ restoring: [LayoutBatchMove],
        feedback: LayoutBarFeedbackCenter,
        execute: @escaping @MainActor (LayoutBatchMove) async -> LayoutBatchMoveOutcome
    ) -> Task<Void, Never> {
        ExplicitLayoutEdit.task {
            var outcomes = [LayoutBatchMoveOutcome]()
            for move in restoring {
                await outcomes.append(LayoutBatchMoveUndo.run(move, using: execute))
            }
            if let refusal = LayoutBatchMoveUndo.refusal(for: outcomes) {
                feedback.post(refusal)
            }
        }
    }
}

/// What Simple Mode leaves out of the pane, by the rules that hide the same things in Settings.
enum IconPaneSimpleMode {
    static func offersSwapBar(simpleMode: Bool) -> Bool {
        offers("advanced.enableSwapBar", simpleMode: simpleMode)
    }

    /// The swap and Zen Mode go by their shortcuts, the settings that stand for them, not by the swap bar's.
    static func offersSwap(simpleMode: Bool) -> Bool {
        offers("hotkeys.toggleSwap", simpleMode: simpleMode)
    }

    static func offersZenMode(simpleMode: Bool) -> Bool {
        offers("hotkeys.toggleZenMode", simpleMode: simpleMode)
    }

    static func offersProfiles(simpleMode: Bool) -> Bool {
        !simpleMode || !SettingsSidebarPanes.fullModeOnly.contains(.profiles)
    }

    /// The readouts belong to the camera and microphone alerts, a Full-only setting.
    static func offersRecordingReadouts(simpleMode: Bool) -> Bool {
        offers("visibility.enableRecordingWatch", simpleMode: simpleMode)
    }

    /// Whether the pane offers what the settings search entry id stands for.
    private static func offers(_ id: String, simpleMode: Bool) -> Bool {
        !simpleMode || !SearchIndex.fullModeOnlyIDs.contains(id)
    }
}
