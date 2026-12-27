//
//  TroubleshootingChecks.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import Foundation

/// The checks each symptom runs, worked out from the facts alone so each rule can be tested.
enum TroubleshootingChecks {
    static func checks(
        for symptom: TroubleshootingSymptom,
        facts: TroubleshootingFacts,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [TroubleshootingCheck] {
        switch symptom {
        case .iconMissing:
            [accessibility(facts), layoutAccess(facts), readsMenuBar(facts), iconPlacement(facts), drawn(facts), switchedOff(facts)]
                + [alwaysHidden(facts), zenMode(facts)].compactMap(\.self)
        case .wrongOrder:
            [arrangement(facts), layoutAccess(facts), readsMenuBar(facts)] + [profile(facts)].compactMap(\.self)
        case .hiddenItemsWontShow:
            [zenMode(facts), hiddenSection(facts), iconPlacement(facts)]
                + [iconClick(facts), alwaysHidden(facts)].compactMap(\.self) + [revealGestures(facts)]
        case .thawBarOpens:
            facts.displays.indices.map { thawBar(on: facts.displays[$0], index: $0, now: now, calendar: calendar) }
        case .looksDifferent:
            [ownLook(facts), spaceLook(facts)] + [profile(facts)].compactMap(\.self)
        }
    }

    /// Up to two actions: those of the checks that found something first, then the symptom's own.
    static func actions(
        for symptom: TroubleshootingSymptom,
        checks: [TroubleshootingCheck],
        turnedOff: Set<SettingsNavigationIdentifier>
    ) -> [TroubleshootingAction] {
        let found = checks.filter { !$0.isOK }.compactMap(\.action)
        let offered = (found + symptom.defaultActions).filter { action in
            action.page.map { !turnedOff.contains($0) } ?? true
        }
        return Array(offered.uniqued().prefix(2))
    }

    /// The display an action's page opens on, taken from the first check that found something and offers the action.
    static func selection(for action: TroubleshootingAction, checks: [TroubleshootingCheck]) -> AppNavigationState.SettingsSelection? {
        checks.lazy.filter { !$0.isOK && $0.action == action }.compactMap(\.selection).first
    }

    private static let app = Constants.displayName
    private static let arrow = Constants.menuArrow

    // MARK: Permissions and reading

    private static func accessibility(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        facts.hasAccessibility
            ? .pass("accessibility", "Accessibility is on for \(app).")
            : .flag(
                "accessibility",
                "Accessibility is off, so \(app) can't read or move menu bar items.",
                detail: "Turn it on in System Settings \(arrow) Privacy & Security \(arrow) Accessibility."
            )
    }

    private static func layoutAccess(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        facts.hasLayoutAccess
            ? .pass("layoutAccess", "Menu Bar Layout Access is granted.")
            : .flag("layoutAccess", "Menu Bar Layout Access isn't granted, so \(app) can't put items in their sections and order.")
    }

    private static func readsMenuBar(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        if !facts.appsOutOfReach.isEmpty {
            return .flag(
                "readsMenuBar",
                "\(app) can't see the items of \(facts.appsOutOfReach.formatted(.list(type: .and))), so it can't hide or arrange them.",
                detail: "Quit and reopen the app, or relaunch \(app) from Layout.",
                action: .layout
            )
        }
        return facts.itemCount > 0
            ? .pass("readsMenuBar", "\(app) can read every app's menu bar items.")
            : .flag("readsMenuBar", "\(app) doesn't see any menu bar items yet.")
    }

    // MARK: The Thaw icon

    private static func iconPlacement(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        switch facts.icon {
        case .inMenuBar:
            .pass("icon", "The \(app) icon is in the menu bar.")
        case .turnedOff:
            .flag("icon", "The \(app) icon is turned off in General.", action: .general)
        case .deniedBySystem:
            .flag(
                "icon",
                "macOS isn't allowing \(app) in the menu bar.",
                detail: "Switch it back on in System Settings \(arrow) Menu Bar.",
                action: .menuBarSystemSettings
            )
        case .menuBarFull:
            .flag("icon", "The menu bar is full, so macOS has no room for the \(app) icon.", detail: "Quit a few menu bar apps to make room.")
        case .outsideApplications:
            .flag(
                "icon",
                "\(app) runs from outside the Applications folder, so macOS can leave its icon off the menu bar.",
                detail: "Quit \(app), move it into the main Applications folder (not the one in your home folder) and open it again."
            )
        case .notPlaced:
            .flag(
                "icon",
                "The \(app) icon isn't in the menu bar.",
                detail: "Check that \(app) is switched on in System Settings \(arrow) Menu Bar.",
                action: .menuBarSystemSettings
            )
        }
    }

    /// Only while the icon is there to click. A swap shows hidden items too.
    private static func iconClick(_ facts: TroubleshootingFacts) -> TroubleshootingCheck? {
        guard facts.icon == .inMenuBar else { return nil }
        return switch facts.iconClick {
        case .showHiddenItems: .pass("iconClick", "Clicking the \(app) icon shows hidden items.")
        case .swap: .pass("iconClick", "Clicking the \(app) icon swaps shown and hidden items.")
        case .search: .flag("iconClick", "Clicking the \(app) icon opens search instead of showing hidden items.", action: .general)
        }
    }

    // MARK: What macOS draws

    private static func drawn(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        let notDrawn = facts.notDrawn.formatted(.list(type: .and))
        if facts.isOutOfRoom {
            return .flag(
                "drawn",
                facts.notDrawn.isEmpty
                    ? "The menu bar has no room for every item, so macOS is hiding some."
                    : "The menu bar has no room for every item, so macOS is hiding some, including \(notDrawn).",
                detail: "Move some items to Hidden to make room.",
                action: .layout
            )
        }
        if !facts.hiddenByMacOS.isEmpty {
            return .flag("drawn", hiddenByMacOS(facts.hiddenByMacOS), action: .layout)
        }
        return facts.notDrawn.isEmpty
            ? .pass("drawn", "macOS is drawing every item in Visible.")
            : .flag("drawn", "macOS isn't drawing \(notDrawn), and \(app) can't tell why.", action: .layout)
    }

    /// Names the folder as the cause only when every item's app can be moved out of it, as Layout's warning does.
    private static func hiddenByMacOS(_ items: [HiddenByMacOSWarning.Item]) -> LocalizedStringResource {
        let names = Array(items.map(\.name).uniqued())
        let list = names.formatted(.list(type: .and))
        guard items.allSatisfy({ $0.place == .movable }) else {
            return "macOS leaves \(list) off the menu bar while other items are hidden."
        }
        return names.count == 1
            ? "\(list) runs from outside the Applications folder, so macOS leaves it off the menu bar while other items are hidden."
            : "\(list) run from outside the Applications folder, so macOS leaves them off the menu bar while other items are hidden."
    }

    private static func switchedOff(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        guard let apps = facts.switchedOffApps else {
            return .flag(
                "switchedOff",
                "\(app) can't read which apps are switched off in System Settings \(arrow) Menu Bar.",
                detail: "Check there that the app is switched on.",
                action: .menuBarSystemSettings
            )
        }
        let list = apps.formatted(.list(type: .and))
        return switch apps.count {
        case 0: .pass("switchedOff", "No menu bar app is switched off in System Settings \(arrow) Menu Bar.")
        case 1: .flag("switchedOff", "\(list) is switched off in System Settings \(arrow) Menu Bar.", action: .menuBarSystemSettings)
        default: .flag("switchedOff", "\(list) are switched off in System Settings \(arrow) Menu Bar.", action: .menuBarSystemSettings)
        }
    }

    // MARK: Sections and revealing

    private static func zenMode(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        guard let cause = facts.zenCause else { return .pass("zenMode", "Zen Mode is off.") }
        return .flag("zenMode", "Zen Mode is on, so hidden items stay hidden.", detail: cause.explanation, action: .visibility)
    }

    private static func hiddenSection(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        facts.hiddenItemCount > 0
            ? .pass("hidden", "There are items in Hidden.")
            : .flag("hidden", "Nothing is in Hidden, so there's nothing to show.", action: .layout)
    }

    /// Only while the Always Hidden section is on.
    private static func alwaysHidden(_ facts: TroubleshootingFacts) -> TroubleshootingCheck? {
        guard facts.isAlwaysHiddenSectionEnabled else { return nil }
        guard !facts.alwaysHiddenItems.isEmpty else { return .pass("alwaysHidden", "Nothing is in Always Hidden.") }
        let detail: LocalizedStringResource? = switch facts.alwaysHiddenGesture {
        case .doubleClick: "Double-click the \(app) icon to show Always Hidden items."
        case .optionClick: "Option-click the \(app) icon to show Always Hidden items."
        case nil: nil
        }
        return .flag("alwaysHidden", "Always Hidden holds \(facts.alwaysHiddenItems.formatted(.list(type: .and))).", detail: detail, action: .layout)
    }

    private static func revealGestures(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        facts.revealsFromMenuBar
            ? .pass("reveal", "Hidden items also show from an empty part of the menu bar.")
            : .flag(
                "reveal",
                "Clicking, hovering and scrolling in the menu bar are all off.",
                detail: ShowHiddenItemsOnRow.explanation(anyOn: false),
                action: .visibility
            )
    }

    // MARK: Order and look

    private static func arrangement(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        facts.isManualArrangement
            ? .flag("arrangement", "Item arrangement is Manual, so \(app) moves an item only when you arrange it in Layout.", action: .layout)
            : .pass("arrangement", "Item arrangement is Automatic, so \(app) keeps items in your Layout order.")
    }

    /// A profile brings its own layout and look, so one a rule applied is a likely cause. Nil when no profile is
    /// active or the app didn't record why it is.
    private static func profile(_ facts: TroubleshootingFacts) -> TroubleshootingCheck? {
        guard let profile = facts.activeProfile, let activation = profile.activation else { return nil }
        let name = profile.name
        if activation.restoredAtLaunch {
            return .pass("profile", "The active profile, \(name), carried over when \(app) started.")
        }
        return switch activation.source {
        case .you: .pass("profile", "You chose the active profile, \(name).")
        case .focus: .flag("profile", "Your Focus applied the profile \(name), which brings its own layout and look.", action: .profiles)
        case .space: .flag("profile", "A Space applied the profile \(name), which brings its own layout and look.", action: .profiles)
        case .display: .flag("profile", "A display applied the profile \(name), which brings its own layout and look.", action: .profiles)
        }
    }

    private static func ownLook(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        facts.drawsOwnLook
            ? .flag("ownLook", "\(app) draws its own look over the menu bar.", action: .appearance)
            : .pass("ownLook", "\(app) leaves the menu bar's look to macOS.")
    }

    private static func spaceLook(_ facts: TroubleshootingFacts) -> TroubleshootingCheck {
        if facts.activeSpaceHasOwnLook {
            return .flag("spaceLook", "This Space has its own menu bar look.", action: .appearance)
        }
        return facts.otherSpacesHaveOwnLook
            ? .flag("spaceLook", "Other Spaces have their own menu bar look, so it changes as you switch Spaces.", action: .appearance)
            : .pass("spaceLook", "Every Space has the same menu bar look.")
    }

    // MARK: The Thaw Bar

    /// Two displays can share a name, so each row is told apart by its place in the list.
    private static func thawBar(on display: TroubleshootingFacts.Display, index: Int, now: Date, calendar: Calendar) -> TroubleshootingCheck {
        let id = "thawBar.\(index)"
        let name = display.name
        let onDisplay = display.uuid.map(AppNavigationState.SettingsSelection.display)
        if display.usesThawBar {
            return .flag(id, "\(name) is set to show hidden items in the \(app) Bar.", action: .visibility, selection: onDisplay)
        }
        if let notice = ThawBarFallbackNotice.content(for: display.fallback, settingIsOn: false, simpleMode: false, now: now, calendar: calendar) {
            return .flag(
                id,
                "\(name) is set to use the menu bar, but the \(app) Bar opened there.",
                detail: notice.message,
                action: .thawBar,
                selection: onDisplay
            )
        }
        return display.usesThawBarForAlwaysHidden
            ? .flag(id, "\(name) is set to show Always Hidden items in the \(app) Bar.", action: .thawBar, selection: onDisplay)
            : .pass(id, "\(name) shows hidden items in the menu bar.")
    }
}
