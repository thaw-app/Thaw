//
//  SearchIndex+Panes.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

nonisolated extension SearchIndex {
    // MARK: Pane Rows

    static let paneEntries: [SearchEntry] = [
        SearchEntry(
            id: "pane.general",
            title: "General",
            descriptionText: nil,
            pane: .general,
            keywords: String(
                localized: "general, launch, startup, login, icon, reveal, show, hide, hover, click, scroll, rehide, gesture",
                comment: "Words that find the General page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.privacy",
            title: "Privacy",
            descriptionText: nil,
            pane: .privacy,
            keywords: String(
                localized: "privacy, permissions, accessibility, screen recording, network, what thaw sees, data, tracking, analytics",
                comment: "Words that find the Privacy page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.menuBarLayout",
            title: "Layout",
            descriptionText: nil,
            pane: .menuBarLayout,
            keywords: String(
                localized: "layout, arrange, drag, reorder, sections, reset, overflow, system items, always hidden, divider",
                comment: "Words that find the Layout page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.widgets",
            title: "Widgets",
            descriptionText: nil,
            pane: .widgets,
            keywords: String(
                localized: "widgets, widget, glance, custom icon, combined icon, battery, wi-fi, panel, status menu",
                comment: "Words that find the Widgets page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.displays",
            title: "Displays",
            descriptionText: nil,
            pane: .displays,
            keywords: String(
                localized: "display, monitor, screen, notch, spacing, ice bar, thaw bar, arrangement",
                comment: "Words that find the Displays page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.thawBar",
            titleKey: "\(Constants.displayName) Bar",
            titleText: "\(Constants.displayName) Bar",
            descriptionText: String(localized: "Turn the \(Constants.displayName) Bar on per display, choose its layout, and set where it opens."),
            pane: .thawBar,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "ice bar, thaw bar, hidden, separate bar, layout, horizontal, vertical, grid, placement, location, dedicated bar",
                comment: "Words that find the Thaw Bar page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.spaces",
            title: "Spaces",
            descriptionText: nil,
            pane: .displays,
            keywords: String(
                localized: "spaces, space, per-space, desktop, desktops, fullscreen, mission control, hide, reveal, strip",
                comment: "Words that find the Spaces tab of the Displays page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.menuBarAppearance",
            title: "Appearance",
            descriptionText: nil,
            pane: .menuBarAppearance,
            keywords: String(
                localized: "appearance, tint, color, shadow, border, shape, background, dark mode, fill, glass",
                comment: "Words that find the Appearance page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.hotkeys",
            title: "Shortcuts",
            descriptionText: nil,
            pane: .hotkeys,
            keywords: String(
                localized: "hotkey, shortcut, keyboard, toggle, search",
                comment: "Words that find the Shortcuts page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.profiles",
            title: "Profiles",
            descriptionText: nil,
            pane: .profiles,
            keywords: String(
                localized: "profile, preset, layout, snapshot",
                comment: "Words that find the Profiles page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "profiles.shortcuts",
            title: "Profile shortcuts",
            descriptionText: String(localized: "Apply a profile with a keyboard shortcut."),
            pane: .profiles,
            section: "What switches to this profile",
            keywords: String(
                localized: "profile, shortcut, hotkey, keyboard, apply, switch",
                comment: "Words that find the Profile shortcuts setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "profiles.switching",
            title: "Switch profiles by display, Space or Focus",
            descriptionText: String(localized: "Choose a profile, then the display, Space or Focus that switches to it."),
            pane: .profiles,
            section: "What switches to this profile",
            keywords: String(
                localized: "switch, automatic, display, space, focus, focus filter, profile switching",
                comment: "Words that find the Switch profiles by display, Space or Focus setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.scripts",
            title: "Scripts",
            descriptionText: String(localized: "Run scripts before and after a profile switches."),
            pane: .scripts,
            keywords: String(
                localized: "scripts, scripting, shell, applescript, hook, automation, profile switch",
                comment: "Words that find the Scripts page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "privacy.otherApps",
            title: "Apps that change settings",
            descriptionText: String(localized: "Apps you approve can change settings with thaw:// links."),
            pane: .privacy,
            keywords: String(
                localized: "url, scheme, thaw://, other apps, allow, approve, xpc",
                comment: "Words that find the Apps that change settings setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.triggers",
            title: "Triggers",
            descriptionText: String(localized: "Show menu bar items while an app is running."),
            pane: .triggers,
            keywords: String(
                localized: "trigger, app running, launch, quit, conditional, show, reveal, rules, automation",
                comment: "Words that find the Triggers page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.tools",
            title: "Troubleshooting",
            descriptionText: nil,
            pane: .tools,
            keywords: String(
                localized: "tools, diagnostics, logging, logs, reset, cache, permissions, control center, troubleshoot",
                comment: "Words that find the Troubleshooting page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.modules",
            title: "Modules",
            descriptionText: "Optional parts of Thaw that run as their own apps.",
            pane: .modules,
            keywords: String(
                localized: "extras, module, modules, extension, add-on, plugin, automation, scripts, optional",
                comment: "Words that find the Modules page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "modules.automation",
            title: "What runs on its own",
            descriptionText: String(localized: "Every rule that makes \(Constants.displayName) act on its own, and what it did recently."),
            pane: .modules,
            keywords: String(
                localized: "automatic, automation, rules, overview, recently, focus, space, display, zen mode, triggers, scripts",
                comment: "Words that find the What runs on its own setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "modules.profiles",
            title: "Profiles",
            descriptionText: String(localized: "Turn saved layouts that switch by display, Space, Focus or shortcut on or off."),
            pane: .modules,
            keywords: String(
                localized: "profiles, module, layouts, switch, on, off",
                comment: "Words that find the Profiles setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "modules.scripts",
            title: "Scripts",
            descriptionText: String(localized: "Turn the Scripts module on or off."),
            pane: .modules,
            keywords: String(
                localized: "scripts, module, automation, on, off",
                comment: "Words that find the Scripts setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "modules.triggers",
            title: "Triggers",
            descriptionText: String(localized: "Turn the Triggers module on or off."),
            pane: .modules,
            keywords: String(
                localized: "triggers, module, app running, icon changes, on, off",
                comment: "Words that find the Triggers setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "modules.widgets",
            title: "Widgets",
            descriptionText: String(localized: "Turn the Widgets module on or off."),
            pane: .modules,
            keywords: String(
                localized: "widgets, module, battery, wi-fi, status icon, on, off",
                comment: "Words that find the Widgets setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "scripts.profileSwitch",
            title: "Before and after a profile switches",
            descriptionText: String(localized: "Opens the Scripts module, where you edit the scripts that run when a profile switches."),
            pane: .scripts,
            keywords: String(
                localized: "scripts, before, after, profile switch, hook, shell, applescript, edit",
                comment: "Words that find the Before and after a profile switches setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "pane.about",
            title: "About",
            descriptionText: nil,
            pane: .about,
            keywords: String(
                localized: "about, version, update, credits, license",
                comment: "Words that find the About page in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
    ]
}
