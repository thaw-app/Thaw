//
//  ShortcutNotice.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension View {
    /// Puts one line under a shortcut's row when its keys won't work or something else uses them, with the fix when
    /// another Thaw shortcut has them. VoiceOver reads it with the row, and announces it when an edit brings it up.
    /// Shown whatever the descriptions setting says, since it explains a shortcut that may not work.
    func shortcutNotice(for hotkey: Hotkey) -> some View {
        modifier(ShortcutNoticeModifier(hotkey: hotkey))
    }
}

extension EnvironmentValues {
    /// Where shortcut notices read the shortcuts macOS has turned on.
    @Entry var systemShortcuts: @MainActor () -> SystemShortcuts = SystemShortcuts.recent
}

private struct ShortcutNoticeModifier: ViewModifier {
    @Environment(AppState.self) private var appState
    @Environment(\.systemShortcuts) private var system
    let hotkey: Hotkey

    /// What the row shows, so a notice is announced only when the row's own keys or their refusal brought it up.
    private struct Shown: Equatable {
        var combination: KeyCombination?
        var isRefused: Bool
        var conflict: ShortcutConflict?
    }

    func body(content: Content) -> some View {
        let roster = ThawShortcutRoster(appState)
        let conflict = hotkey.keyCombination == nil ? nil : roster.conflict(for: hotkey, system: system())
        // Built as ThawUI's annotations are, which form rows lay out reliably.
        VStack(alignment: .leading, spacing: .annotationDefaultSpacing) {
            content
            if let conflict {
                ShortcutNoticeLine(conflict: conflict, roster: roster, hotkey: hotkey)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .onChange(of: Shown(combination: hotkey.keyCombination, isRefused: hotkey.isRefused, conflict: conflict)) { old, new in
            guard
                let conflict = new.conflict,
                conflict != old.conflict,
                old.combination != new.combination || old.isRefused != new.isRefused
            else {
                return
            }
            AccessibilityAnnouncements.post(roster.message(for: conflict))
        }
    }
}

/// The notice itself, with the warning triangle System Settings marks a clashing shortcut with, and a button when
/// the fix is Thaw's to make.
private struct ShortcutNoticeLine: View {
    let conflict: ShortcutConflict
    let roster: ThawShortcutRoster
    let hotkey: Hotkey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.tight) {
            Label {
                Text(roster.message(for: conflict))
                    .foregroundStyle(ThawInk.supporting)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
            .font(ThawType.sublabel)
            if case let .thaw(others) = conflict {
                Spacer()
                Button {
                    roster.clear(others)
                    // Only one of two registrations of the same keys may have succeeded.
                    if hotkey.isRefused {
                        hotkey.claimAgain()
                    }
                } label: {
                    Text("Use Only Here", comment: "A button under a shortcut that takes its keys away from the other Thaw shortcuts that have them.")
                }
                .buttonStyle(.settingsGlass)
                .accessibilityHint(Text("Removes the shortcut from \(roster.names(others))", comment: "Lists the other shortcuts with the same keys."))
            }
        }
    }
}

/// Thaw's shortcuts that are listened for, to compare a row's keys against and to name what else has them.
/// Profiles' are among them only while Profiles is on.
@MainActor
struct ThawShortcutRoster {
    typealias Target = HotkeysSettingsLink.Target

    let hotkeys: [Target: Hotkey]
    private let name: (Target) -> String

    init(_ appState: AppState) {
        var hotkeys = [Target: Hotkey]()
        for hotkey in appState.settings.hotkeys.hotkeys {
            hotkeys[Target(kind: .action, id: hotkey.action.rawValue)] = hotkey
        }
        for (identifier, hotkey) in appState.menuBarManager.itemHotkeys {
            hotkeys[Target(kind: .item, id: identifier)] = hotkey
        }
        for (id, hotkey) in appState.profileManager.profileHotkeys {
            hotkeys[Target(kind: .profile, id: id.uuidString)] = hotkey
        }
        self.hotkeys = hotkeys
        name = { [weak appState] target in
            appState.map { Self.name(of: target, in: $0) } ?? target.id
        }
    }

    func conflict(for hotkey: Hotkey, system: SystemShortcuts) -> ShortcutConflict? {
        ShortcutConflicts(thaw: hotkeys.compactMapValues(\.keyCombination), system: system).conflict(
            for: hotkey.keyCombination,
            of: hotkeys.first { $0.value === hotkey }?.key,
            typing: hotkey.keyCombination?.key.keyEquivalent ?? "",
            isRefused: hotkey.isRefused
        )
    }

    func message(for conflict: ShortcutConflict) -> String {
        switch conflict {
        case let .thaw(others):
            String(
                localized: "Also used by \(names(others))",
                comment: "Under a shortcut whose keys other Thaw shortcuts use too; names them"
            )
        case let .refused(combination):
            String(
                localized: "\(Constants.displayName) couldn’t turn on \(combination.displayValue(spaceName: String(localized: HotkeyRecorderStrings.thaw.spaceKey))). Try another shortcut.",
                comment: "Under a shortcut macOS refused. The app's name, then the keys, such as ⌃⌥⌘K."
            )
        case let .macOS(name?):
            macOSUse(name)
        case .macOS(nil):
            String(localized: "This is also a macOS shortcut.", comment: "Under a shortcut whose keys macOS also uses, when it can't tell for what.")
        case let .standard(standard) where standard.isMacOS:
            macOSUse(String(localized: standard.title))
        case let .standard(standard):
            String(localized: "Apps also use this for “\(String(localized: standard.title))”.", comment: "Under a shortcut. A command every app has in its menus, such as Copy.")
        }
    }

    private func macOSUse(_ name: String) -> String {
        String(localized: "macOS also uses this for “\(name)”.", comment: "Under a shortcut. A macOS shortcut's name as System Settings shows it, or an Apple menu command.")
    }

    /// The shortcuts' names, listed.
    func names(_ targets: [Target]) -> String {
        targets.map(name).formatted(.list(type: .and))
    }

    /// Takes the keys away from these shortcuts, which saves the change as a recorder's Clear does.
    func clear(_ targets: [Target]) {
        for target in targets {
            hotkeys[target]?.keyCombination = nil
        }
    }

    /// The name the Shortcuts page lists the shortcut by.
    private static func name(of target: Target, in appState: AppState) -> String {
        switch target.kind {
        case .action:
            return HotkeyAction(rawValue: target.id)?.settingsRow.map { String(localized: $0.title) } ?? target.id
        case .profile:
            return appState.profileManager.profiles.first { $0.id.uuidString == target.id }?.name ?? target.id
        case .item:
            let customNames = MenuBarItemDisplayName.customNames()
            if let item = appState.itemInventory.managedItems.first(where: { $0.uniqueIdentifier == target.id }) {
                return MenuBarItemDisplayName.displayName(for: item, customNames: customNames)
            }
            return MenuBarItemHotkeyRow.lastKnownName(for: target.id, customNames: customNames)
        }
    }
}
