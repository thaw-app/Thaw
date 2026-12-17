//
//  SeamAppState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import Observation
import PlatformRuntimeKit
import ThawCapture

/// Seam: `AppState` is Punkto's own state, so the vendored call sites stay verbatim.
typealias AppState = PunktoEngineState

/// Seam: the part of Thaw's MenuBarManager the engine reaches.
@MainActor @Observable
final class MenuBarManager {
    @ObservationIgnored let barSettling: BarSettling
    @ObservationIgnored let nativeAppHidingExperiment = NativeAppHidingExperiment()
    @ObservationIgnored weak var state: PunktoEngineState?

    var runtimeSectionController: RuntimeSectionController? { state?.sectionController }

    var sectionController: any MenuBarSectionControlling {
        runtimeSectionController ?? InertSectionController()
    }

    /// Verbatim.
    var revealedSectionChanges: AnyPublisher<MenuBarSectionName?, Never> {
        runtimeSectionController?.$revealedSection.eraseToAnyPublisher()
            ?? Empty(completeImmediately: false).eraseToAnyPublisher()
    }

    init(barSettling: BarSettling) {
        self.barSettling = barSettling
    }

    var nativeHiddenBundleIDs: Set<String> {
        guard let state, state.usesNativeHiding() else { return [] }
        return state.hiddenBundleIDs()
    }

    /// The Visible icon or the Hidden divider, once Punkto supplies its window.
    func controlItem(withName name: MenuBarSectionName) -> ControlItem? {
        guard let windows = state?.controlWindows() else { return nil }
        let window: NSWindow? = switch name {
        case .visible: windows.visible
        case .hidden: windows.hidden
        default: nil
        }
        return window.map(ControlItem.init(window:))
    }

    @discardableResult
    func setSection(
        _ section: MenuBarSectionName,
        items: [MenuBarItem],
        atomically: Bool = false
    ) -> MenuBarGroupMoveRefusal? {
        runtimeSectionController?
            .setSection(section, items: items, atomically: atomically)
            .map(MenuBarGroupMoveRefusal.init)
    }

    /// MenuBarManager.swift's, without the Thaw Bar's leading-edge watcher.
    func setRevealHideTransitionActive(_ active: Bool) {
        barSettling.note(.revealTransition(active: active))
    }

    /// MenuBarManager.swift's hold check, verbatim; Punkto's status item does the nudge.
    @discardableResult
    func requestMenuBarAgentPositionRefresh() -> Bool {
        guard barSettling.hold(for: .agentNudge) == nil else {
            diagLog.debug(
                "Skipping MenuBarAgent position refresh: reveal/hide transition or reflow still settling"
            )
            return false
        }
        return state?.onRequestMenuBarAgentPositionRefresh() ?? false
    }

    private let diagLog = DiagLog(category: "MenuBarManager")
}

/// Seam: Thaw's ControlItem is a status item with a window; the engine reads its window number
/// and marks it seated. Punkto's Hidden divider and Visible icon wrap theirs in this.
@MainActor
final class ControlItem {
    let window: NSWindow?
    init(window: NSWindow?) { self.window = window }
    func markSeated() {}
    nonisolated enum RepublishDecision: Equatable {
        case republish(attempt: Int)
        case exhausted
    }

    @discardableResult
    func republishIfUnseated() -> RepublishDecision { .exhausted }
}

@MainActor final class HIDEventManager {
    func stopAll() {}
    func startAll() {}
    func refreshMenuBarItemBoundsLookup() {}
}

@MainActor final class LayoutFeedback {
    func post(_: LayoutBarFeedbackCenter.Event) {}
}

@MainActor enum LayoutBarFeedbackCenter {
    struct Event {}
    static func manualSectionChange() -> Event { Event() }
}

@MainActor final class ImageCache {
    func recaptureIfWarranted(sections _: [MenuBarSectionName]) async {}
    func itemsRenderingBlank(among _: [MenuBarItem], displayID _: CGDirectDisplayID) async -> Set<MenuBarItemTag> { [] }
    func refreshAfterReorder() async {}
}

@MainActor final class MenuBarSpacerManager {
    func ownsWindowID(_: CGWindowID) -> Bool { false }
    static func isSpacerTag(_: MenuBarItemTag) -> Bool { false }
}

@MainActor final class GroupFolders {
    static let autosavePrefix = "Thaw.GroupFolder."
    func ownsWindowID(_: CGWindowID) -> Bool { false }
}

@MainActor @Observable
final class MenuBarItemGroupManager {
    var groupSet: MenuBarItemGroupSet = .empty
}

@MainActor @Observable
final class AppNavigationState {
    enum Identifier { case menuBarLayout }
    var settingsNavigationIdentifier: Identifier?
    var isSettingsPresented = false
}

@MainActor final class ProfileManager {
    var activeProfileID: UUID?
    var pendingApplyProfileID: UUID?
    var layoutTask: Task<Void, Never>?
    func reapplyActiveProfile() {}
}

/// Seam: Punkto has no profiles, so a settle never re-applies one.
nonisolated enum ProfileSettleReapply {
    enum Step: Equatable { case reapply, leavePendingApply, keep }

    struct Record {
        func settle(activeProfileID _: UUID?, pendingApplyProfileID _: UUID?) -> Step { .keep }
    }
}

private extension MenuBarGroupMoveRefusal {
    /// MenuBarManager.swift's one-to-one mapping, verbatim.
    init(_ refusal: RuntimeGroupMoveRefusal) {
        self = switch refusal {
        case let .protectedMember(item): .protectedMember(item: item)
        case let .hidingUnsupported(item): .hidingUnsupported(item: item)
        case let .notHideable(item): .notHideable(item: item)
        case .hidingUnavailable: .hidingUnavailable
        case let .unresolvedMembers(missingCount): .unresolvedMembers(missingCount: missingCount)
        }
    }
}

/// Seam: GlyphCapturePolicy's constant and width check, which OverflowDeficits reads, verbatim.
enum MenuBarItemImageCache {
    static nonisolated let minimumTrustedGlyphWidth: CGFloat = 15

    static nonisolated func isCollapsedWidth(_ width: CGFloat) -> Bool {
        width < minimumTrustedGlyphWidth
    }
}

/// Seam: Items/Interaction/MenuBarItemEventSupport.swift's Duration helper, verbatim.
nonisolated extension Duration {
    var milliseconds: Double {
        let (seconds, attoseconds) = components
        return Double(seconds) * 1000 + Double(attoseconds) / 1_000_000_000_000_000
    }
}

/// Seam: Thaw's native per-app hiding experiment is cut; the engine only asks whether it is on.
@MainActor
final class NativeAppHidingExperiment {
    var isActive: Bool { false }
    var switchedOnForReveal: Set<String> { [] }
}

/// Seam: AXCropRules+Geometry.swift's isContaminatedByNativeOverflow and its constant, verbatim.
nonisolated enum AXCropRules {
    static func isContaminatedByNativeOverflow(
        _ bounds: CGRect,
        overflowBounds: [CGRect],
        minimumOverflowCoverage: CGFloat = nativeOverflowCoverageFraction
    ) -> Bool {
        MenuBarItemGeometry.isFoldedBehindNativeOverflow(
            bounds,
            overflowBounds: overflowBounds,
            minimumCoverage: minimumOverflowCoverage
        ) || overflowBounds.contains { overflow in
            let overlap = bounds.intersection(overflow)
            return !overlap.isNull && overlap.width > 0 && overlap.height > 0
                && overlap.width >= overflow.width * minimumOverflowCoverage
        }
    }

    static let nativeOverflowCoverageFraction: CGFloat = 0.5
}

/// Seam: the engine's AppSettings is Punkto's settings object.
typealias AppSettings = PunktoEngineSettings

extension PunktoEngineSettings {
    static let engineDefaults = PunktoEngineSettings()
}

extension NativeAppHidingExperiment {
    func noteRevealStarting(hiddenBundleIDs _: Set<String>, alreadyRevealed _: Bool) {}
}

/// Seam: the layout editor's tile, which updateNewItemsPlacement reads. Punkto has no layout editor.
@MainActor
final class LayoutBarArrangedView {
    enum Kind {
        case item(MenuBarItem)
        case other
    }

    var kind: Kind = .other
    var isNewItemsBadge = false
}

/// Seam: Thaw's OverflowFallbackIcon is a SwiftUI icon cache; the engine only evicts a dead process.
enum OverflowFallbackIcon {
    static func forgetIcon(forPID _: pid_t) {}
}

/// Seam: Thaw's ItemPressWatch learns which apps quit on an Accessibility press; the engine never presses.
enum ItemPressWatch {
    static func noteQuit(pid _: pid_t) {}
}

/// Seam: Thaw's SingleInstanceRule launch-argument parsing. Punkto doesn't restart itself when apps
/// refuse its Accessibility reads: it can't mark a launch it started, so a restart could repeat on every
/// launch. Every launch answers as the restart already taken, so AccessRefusalRestart stands down at once.
nonisolated enum SingleInstanceRule {
    static func relaunchedFrom(arguments _: [String]) -> pid_t? { getpid() }
}

extension MenuBarItemImageCache {
    /// Seam: blank-glyph detection reads a screen capture, which the engine does not take.
    static nonisolated func blankTags(in _: [MenuBarItem], from _: ScreenCapture.MenuBarHostingCapture) -> Set<MenuBarItemTag> { [] }
}
