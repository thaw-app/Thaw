//
//  IconPaneBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// The bar under the sidebar's cards: Thaw's icon and name, then the list switch, Settings, More and the pin. While
/// apps are selected it acts on them instead.
struct IconPaneBar: View {
    let state: IconPaneState
    let run: (IconPaneCommand) -> Void
    /// Whether an update waits, which marks More.
    let updateAvailable: Bool
    @ThawScaledMetric private var appIcon = PanelMetrics.appIcon

    var body: some View {
        let selected = state.selectedApps
        ZStack {
            if selected.isEmpty {
                appBar
                    .transition(.opacity)
            } else {
                selectionBar(selected)
                    .transition(.opacity)
            }
        }
        .padding(.leading, ThawSpacing.inset)
        .padding(.trailing, ThawSpacing.compact)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .thawAnimation(ThawMotion.quick, value: selected.isEmpty)
    }

    private var appBar: some View {
        HStack(spacing: ThawSpacing.hairline) {
            HStack(spacing: ThawSpacing.base) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: appIcon, height: appIcon)
                    .accessibilityHidden(true)
                Text(verbatim: Constants.displayName)
                    .font(ThawType.label)
                    .lineLimit(1)
            }
            Spacer(minLength: ThawSpacing.base)
            IconPaneAppList.layoutToggle(state: state, place: .bar)
            settings
            more
            IconPaneAppList.pin(state: state, run: run, place: .bar)
        }
    }

    /// How many apps are selected, a button for each section they can go to, and Deselect All. The buttons move the
    /// selection as its context menu does, and are the bar's stops for the arrow keys.
    private func selectionBar(_ selected: [IconPaneApp]) -> some View {
        HStack(spacing: ThawSpacing.hairline) {
            Text("\(selected.count) apps selected")
                .font(ThawType.label)
                .lineLimit(1)
            Spacer(minLength: ThawSpacing.base)
            ForEach(IconPaneKeys.barTargets(content: state.shown, selection: state.selection), id: \.self) { target in
                selectionButton(target, selected: selected)
            }
        }
    }

    private func selectionButton(_ target: IconPaneTarget, selected: [IconPaneApp]) -> some View {
        let name = target.fixedName ?? ""
        return Button {
            if case let .destination(section) = target {
                if let move = IconPaneArrange.send(selected, to: section) {
                    run(move)
                }
            } else {
                state.clearSelection()
            }
        } label: {
            Self.symbol(Self.symbolName(of: target))
        }
        .buttonStyle(.plain)
        .help(Text(verbatim: name))
        .accessibilityLabel(Text(verbatim: name))
        .modifier(PanelToolChrome(place: .bar, isFocused: state.focus == target))
    }

    /// A destination shows its card's symbol; Deselect All a cross.
    private static func symbolName(of target: IconPaneTarget) -> String {
        guard case let .destination(section) = target else { return "xmark" }
        return IconPaneCard(section).systemImage
    }

    private var settings: some View {
        Button {
            run(.settings)
        } label: {
            Self.symbol("gearshape")
        }
        .buttonStyle(.plain)
        .help(Text(verbatim: "\(String(localized: "Settings")) ⌘,"))
        .accessibilityLabel(Text("Settings"))
        .modifier(PanelToolChrome(place: .bar, isFocused: state.focus == .settings))
    }

    /// What's New, updates, support and Quit, in a menu. A dot in the accent colour says an update waits.
    private var more: some View {
        Button {
            run(.more)
        } label: {
            Self.symbol("ellipsis")
                .overlay(alignment: .topTrailing) {
                    if updateAvailable {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 6, height: 6)
                    }
                }
        }
        .buttonStyle(.plain)
        .background(IconPaneMenuAnchor { state.moreAnchor = $0 })
        .help(Text(verbatim: IconPaneMoreMenu.name(updateAvailable: updateAvailable)))
        .accessibilityLabel(Text(verbatim: IconPaneMoreMenu.name(updateAvailable: updateAvailable)))
        .modifier(PanelToolChrome(place: .bar, isFocused: state.focus == .more))
    }

    private static func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.callout)
            .foregroundStyle(ThawInk.supporting)
            .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
            .contentShape(Rectangle())
    }
}

nonisolated extension IconPaneKeys {
    /// The sidebar bar's buttons, left to right: while apps are selected, one for each section they can go to and
    /// Deselect All; otherwise the list switch, Settings, More and the pin.
    static func barTargets(content: IconPaneContent, selection: LayoutSelection) -> [IconPaneTarget] {
        let selected = IconPaneArrange.selected(selection, in: content)
        guard !selected.isEmpty else { return [.layoutSwitch, .settings, .more, .pin] }
        return IconPaneArrange.destinations(of: selected, in: content).map(IconPaneTarget.destination) + [.deselectAll]
    }
}

/// The view a sidebar menu opens under, handed to set: the frame of the button or row behind it.
struct IconPaneMenuAnchor: NSViewRepresentable {
    let set: (NSView) -> Void

    func makeNSView(context _: Context) -> NSView {
        let view = FlippedView()
        set(view)
        return view
    }

    func updateNSView(_ view: NSView, context _: Context) {
        set(view)
    }

    /// Top-down, so the menu opens below the bottom edge.
    private final class FlippedView: NSView {
        override var isFlipped: Bool {
            true
        }

        override func hitTest(_: NSPoint) -> NSView? {
            nil
        }
    }
}

/// The More menu: what the sidebar leaves out of its bar, in the order the pane under the icon lists it.
nonisolated enum IconPaneMoreMenu {
    struct Entry: Equatable {
        let title: String
        let command: IconPaneCommand
        /// The shortcut the menu shows, with ⌘ and any extra modifiers.
        var key = ""
        var modifiers: NSEvent.ModifierFlags = []
        /// Shown in place of the entry before it while Option is held.
        var isAlternate = false
    }

    /// What VoiceOver and the tooltip call More: with an update waiting, they say so.
    static func name(updateAvailable: Bool) -> String {
        updateAvailable
            ? String(localized: "More, update available", comment: "The More button in the Thaw icon's sidebar while an update waits to be installed.")
            : String(localized: "More")
    }

    /// What's New, updates when the app offers them, support, then Quit, which Option turns into Restart. Nil between
    /// entries is a separator.
    static func entries(for content: IconPaneContent) -> [Entry?] {
        var entries: [Entry?] = [Entry(title: String(localized: "What’s New…"), command: .whatsNew)]
        if content.offersUpdates {
            entries.append(Entry(title: String(localized: "Check for Updates…"), command: .checkForUpdates))
        }
        entries += [
            Entry(title: String(localized: "Support \(Constants.displayName)…"), command: .support),
            nil,
            Entry(title: IconPaneContent.quitTitle(optionDown: false), command: .quit, key: "q", modifiers: .command),
            Entry(title: IconPaneContent.quitTitle(optionDown: true), command: .restart, key: "q", modifiers: [.command, .option], isAlternate: true),
        ]
        return entries
    }

    /// The entries as a menu whose items run their commands.
    @MainActor
    static func menu(for content: IconPaneContent, run: @escaping (IconPaneCommand) -> Void) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for entry in entries(for: content) {
            guard let entry else {
                menu.addItem(.separator())
                continue
            }
            let item = ClosureMenuItem(title: entry.title) { run(entry.command) }
            item.keyEquivalent = entry.key
            item.keyEquivalentModifierMask = entry.modifiers
            item.isAlternate = entry.isAlternate
            menu.addItem(item)
        }
        return menu
    }
}
