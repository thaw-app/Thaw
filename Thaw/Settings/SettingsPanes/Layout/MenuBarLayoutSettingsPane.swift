//
//  MenuBarLayoutSettingsPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import PlatformRuntimeKit
import SwiftUI
import ThawUI

struct MenuBarLayoutSettingsPane: View {
    @Environment(AppState.self) private var appState
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    let itemManager: MenuBarItemManager
    /// The cards, or the workshop while the hidden enableLayoutWorkshop flag is on. The quick-edit panel keeps the cards.
    var editor = LayoutEditorChoice.current
    @State private var isHidingAvailable = true
    @State private var warnings = LayoutWarningState()
    /// Refresh hidden occupancy from tags, not geometry, to avoid jitter; see MenuBarLayoutGroupsSection.
    @State private var isNothingHidden = false

    private var menuBarManager: MenuBarManager {
        appState.menuBarManager
    }

    private var showsHideByDragHint: Bool {
        // Simple Mode's intro already says this.
        !isSimpleMode && FirstRunHintStore.shared.isPending(.hideByDrag) && isNothingHidden
    }

    /// Each editor hides an app its own way.
    private var hideByDragHint: LocalizedStringResource {
        switch editor {
        case .bars where !iconShowsHiddenItems:
            "Drag an icon into Hidden to tuck it away."
        case .bars:
            "Drag an icon into Hidden to tuck it away. Click \(Constants.displayName)'s icon in the menu bar to bring it back."
        case .workshop:
            "Drag an app down off the menu bar in the picture below to tuck it away. Click \(Constants.displayName)'s icon in the menu bar to bring it back."
        }
    }

    private var iconShowsHiddenItems: Bool {
        let settings = appState.settings
        return settings.general.showThawIcon && !settings.visibility.swapOnThawIconClick && !settings.visibility.searchOnThawIconClick
    }

    private func syncHiddenSectionOccupancy() {
        isNothingHidden = itemManager.managedItems(for: .hidden).isEmpty
            && itemManager.managedItems(for: .alwaysHidden).isEmpty
    }

    /// Show "hiding unsupported" only when the macOS 27 backend reports the visibility restriction unavailable.
    private var isHidingUnavailable: Bool {
        return !isHidingAvailable
    }

    private func syncHidingAvailability() {
        isHidingAvailable = !menuBarManager.sectionController.isHidingUnavailable
    }

    var body: some View {
        // Accessibility alone supports arrangement; without Screen Recording, use app icons as for failed crops.
        let canArrangeLayout = !appState.menuBarManager.isMenuBarHiddenBySystemUserDefaults

        // Full width on purpose: the item rows are the pane.
        ThawForm(readingWidth: .full) {
            if isSimpleMode {
                SimpleModeLayoutIntro()
            }
            if !canArrangeLayout {
                CannotArrangeLayoutView()
            } else {
                let banner = warnings.banner(itemManager: itemManager)
                LayoutWarningView(banner: banner, state: $warnings, itemManager: itemManager)
                if LayoutBanner.allowsTips(beside: banner) {
                    LayoutMultiSelectTipView()
                    LayoutSuggestionCards(itemManager: itemManager)
                    if showsHideByDragHint {
                        ThawFirstRunHint(systemImage: "hand.draw", hideByDragHint) {
                            FirstRunHintStore.shared.dismiss(.hideByDrag)
                        }
                    }
                }
                switch editor {
                case .bars:
                    LayoutBarsSection(itemManager: itemManager, isOutOfRoom: warnings.shortfall.isOutOfRoom)
                case .workshop:
                    LayoutWorkshopSection(itemManager: itemManager)
                }
            }

            LayoutDetailTabs(
                itemManager: itemManager,
                canArrangeLayout: canArrangeLayout,
                isHidingUnavailable: isHidingUnavailable
            )
        }
        .thawAnimation(ThawMotion.settle, value: showsHideByDragHint)
        .modifier(LayoutUndoShortcuts(undoManager: appState.layoutUndo))
        .modifier(LayoutRemovalUndoBar(undoManager: appState.layoutUndo))
        .modifier(LayoutWarningSync(state: $warnings, itemManager: itemManager))
        .modifier(
            HiddenSectionOccupancySync(itemManager: itemManager) {
                syncHiddenSectionOccupancy()
            }
        )
        .onAppear {
            syncHidingAvailability()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            menuBarManager.sectionController.refreshHidingAvailability()
            syncHidingAvailability()
        }
    }
}

/// Isolates membership-change observation here so tag updates do not re-diff the whole pane.
private struct HiddenSectionOccupancySync: ViewModifier {
    let itemManager: MenuBarItemManager
    let sync: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: itemManager.managedItemTags, initial: true) {
            sync()
        }
    }
}

struct LayoutOverflowSection: View {
    @Bindable var settings: LayoutSettings

    var body: some View {
        ThawSection("Overflow and previews") {
            Toggle("Move items that don’t fit into Hidden", isOn: $settings.enableMenuBarItemOverflow)
                .settingsSearchAnchor("advanced.enableMenuBarItemOverflow")
                .annotation(
                    "When the menu bar is full, move the Visible items that don’t fit into Hidden and open them from the \(Constants.displayName) Bar.",
                    more: "Leave this off if you prefer macOS’s » button: macOS keeps the items that don’t fit there, and your layout stays exactly as you arranged it."
                )
            Toggle("Use app icons instead of live previews", isOn: $settings.alwaysUseAppIconForMenuBarItems)
                .settingsSearchAnchor("advanced.alwaysUseAppIconForMenuBarItems")
                .annotation(
                    "Show each item's app icon in the Thaw Bar and Layout instead of a live screenshot.",
                    more: "Turn this on if macOS's overflow arrow shows up in item previews. The real menu bar is unaffected."
                )
        }
    }
}

struct LayoutResetControls: View {
    let itemManager: MenuBarItemManager
    let controlItemsDisabled: Bool
    let alwaysHiddenEnabled: Bool

    var body: some View {
        ThawSection {
            Text("Reset menu bar layout")
        } content: {
            LayoutResetFlow(
                itemManager: itemManager,
                controlItemsDisabled: controlItemsDisabled,
                alwaysHiddenEnabled: alwaysHiddenEnabled
            )
            .settingsSearchAnchor("layout.resetMenuBarLayout")
        }
    }
}

/// Reset, in its titled section: a sentence beside a glass button.
struct LayoutResetFlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let itemManager: MenuBarItemManager
    let controlItemsDisabled: Bool
    let alwaysHiddenEnabled: Bool

    @State private var isResetting = false
    @State private var isConfirming = false
    @State private var status: ResetStatus?

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.inset) {
            HStack(alignment: .top, spacing: ThawSpacing.inset) {
                Text("Moves every movable item except the \(Constants.displayName) icon to the selected section, just like a fresh install.")
                    .font(ThawType.footnote)
                    .foregroundStyle(ThawInk.supporting)
                Spacer(minLength: 16)
                trigger
                    .disabled(isResetting || controlItemsDisabled)
            }

            if let status {
                HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.compact) {
                    if status.isError {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                    }
                    Text(status.message)
                        .foregroundStyle(status.isError ? Color.primary : ThawInk.supporting)
                }
                .font(ThawType.footnote)
                .transition(resetTransition)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .confirmationDialog(
            "Choose where to move the menu bar items:",
            isPresented: $isConfirming,
            titleVisibility: .visible
        ) {
            Button("Visible") { reset(to: .visible) }
            Button("Hidden") { reset(to: .hidden) }
            if alwaysHiddenEnabled {
                Button("Always Hidden") { reset(to: .alwaysHidden) }
            }
            Button("Cancel", role: .cancel) { /* The dialog dismisses itself; cancelling needs no other work. */ }
        }
    }

    private var trigger: some View {
        Button {
            isConfirming = true
        } label: {
            if isResetting {
                ProgressView().controlSize(.small)
            } else {
                Text("Reset Layout…")
            }
        }
        .buttonStyle(.settingsGlass)
    }

    private var resetTransition: AnyTransition {
        .fade(reduceMotion: reduceMotion, animation: ThawMotion.settle)
    }

    private func reset(to target: ResetTarget) {
        isConfirming = false
        isResetting = true
        status = nil

        Task { @MainActor in
            let newStatus: ResetStatus
            do {
                let failures = switch target {
                case .visible: try await itemManager.resetLayoutToVisible()
                case .hidden: try await itemManager.resetLayoutToFreshState()
                case .alwaysHidden: try await itemManager.resetLayoutToAlwaysHidden()
                }
                newStatus = .completed(target: target, failures: failures)
            } catch {
                newStatus = .thrown(error)
            }
            status = newStatus
            if newStatus.isAnnounced {
                AccessibilityAnnouncements.post(newStatus.message)
            }
            isResetting = false
        }
    }

    /// Internal for tests that prevent untouched menu bars from being reported as reset.
    enum ResetTarget: Equatable {
        case visible
        case hidden
        case alwaysHidden
    }

    enum ResetStatus: Equatable {
        case success(ResetTarget)
        /// The reset never started: the menu bar backend is not running, so
        /// nothing was moved and there is nothing to check.
        case notRun
        case partialFailure(Int)
        case failure(String)

        /// Zero failed moves means success only for resets that ran; unstarted resets must not reach here.
        static func completed(target: ResetTarget, failures: Int) -> ResetStatus {
            failures == 0 ? .success(target) : .partialFailure(failures)
        }

        /// engineNotRunning means no attempt, not a failed sweep; report notRun rather than claiming items moved.
        static func thrown(_ error: any Error) -> ResetStatus {
            if case .engineNotRunning? = error as? MenuBarItemManager.LayoutResetError {
                return .notRun
            }
            return .failure(error.localizedDescription)
        }

        /// Announce completion outcomes for VoiceOver; underlying failure text is displayed but not spoken.
        var isAnnounced: Bool {
            switch self {
            case .success, .notRun, .partialFailure: true
            case .failure: false
            }
        }

        var message: String {
            switch self {
            case .success(.hidden): String(localized: "Layout reset. Items were moved to the Hidden section.")
            case .success(.alwaysHidden): String(localized: "Layout reset. Items were moved to the Always Hidden section.")
            case .success(.visible): String(localized: "Layout reset. Items were moved to the Visible section.")
            case .notRun: String(localized: "Nothing was moved: \(Constants.displayName) is not managing the menu bar yet. Try again once your menu bar items appear.")
            case let .partialFailure(count): String(localized: "Reset completed with \(count) items that could not be moved. Check the menu bar and try again if needed.")
            case let .failure(message): String(localized: "Reset failed: \(message)")
            }
        }

        var isError: Bool {
            switch self {
            case .success: false
            case .notRun, .partialFailure, .failure: true
            }
        }
    }
}

/// Shown instead of the editor while macOS auto-hides the menu bar.
struct CannotArrangeLayoutView: View {
    var body: some View {
        ThawEmptyState(
            systemImage: "menubar.rectangle",
            title: "\(Constants.displayName) cannot arrange menu bar items in automatically hidden menu bars.",
            caption: "Turn off automatic menu bar hiding in System Settings \(Constants.menuArrow) Control Center"
        )
    }
}

/// Isolate notch-suggestion cache reads to avoid re-diffing the whole form.
private struct LayoutSuggestionCards: View {
    @Environment(AppState.self) private var appState
    let itemManager: MenuBarItemManager

    /// Bumped on dismissal, so a card disappears at once.
    @State private var dismissals = 0

    private var visibleItems: [MenuBarItem] {
        itemManager.managedItems(for: .visible)
    }

    /// Hints suggest improvements, not failures; closing means "Not now" and suppresses them for a month.
    var body: some View {
        // swiftlint:disable:next redundant_discardable_let
        let _ = dismissals
        let behindNotch = LayoutSuggestions.itemsBehindNotch(visibleItems, notchRects: MenuBarNotchGeometry.rects)
        if !behindNotch.isEmpty, !LayoutSuggestionDismissal.isQuiet(.itemsBehindNotch) {
            ThawFirstRunHint(
                systemImage: "rectangle.topthird.inset.filled",
                behindNotch.count == 1
                    ? "\(LayoutSuggestions.names(of: behindNotch)) is behind the notch. Move it to Hidden and it opens from the \(Constants.displayName) Bar instead."
                    : "\(LayoutSuggestions.names(of: behindNotch)) are behind the notch. Move them to Hidden and they open from the \(Constants.displayName) Bar instead.",
                actionTitle: "Move to Hidden",
                action: { MenuBarSearchItemActions.move(behindNotch, to: .hidden, appState: appState) },
                onDismiss: { dismiss(.itemsBehindNotch) }
            )
        }
        if littleSnitchItemIsMissing, !LayoutSuggestionDismissal.isQuiet(.littleSnitchScriptingAccess) {
            ThawFirstRunHint(
                systemImage: "exclamationmark.triangle",
                "Little Snitch is running, but \(Constants.displayName) can’t see its menu bar icon. In Little Snitch’s settings, under Security, turn on “Allow GUI Scripting access to Little Snitch.”",
                actionTitle: "Open Little Snitch",
                action: openLittleSnitch,
                onDismiss: { dismiss(.littleSnitchScriptingAccess) }
            )
        }
    }

    private var littleSnitchItemIsMissing: Bool {
        LayoutSuggestions.littleSnitchItemIsMissing(
            runningBundleIDs: Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)),
            items: itemManager.managedItems
        )
    }

    private func openLittleSnitch() {
        guard let url = NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: LayoutSuggestions.littleSnitchAppBundleID
        ) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func dismiss(_ kind: LayoutSuggestionDismissal.Kind) {
        LayoutSuggestionDismissal.dismiss(kind)
        dismissals += 1
    }
}
