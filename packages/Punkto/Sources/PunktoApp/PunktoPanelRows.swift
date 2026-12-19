//
//  PunktoPanelRows.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

// Punkto's own rows, and the shared rows and app lists (Shared/MenuBarPanelRows.swift and
// Shared/MenuBarPanelApps.swift, which Thaw's icon pane uses too) with their words from Punkto's string catalog.

extension PanelActionRow {
    init(
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(title: Text(title, bundle: .module), subtitle: subtitle.map { Text($0, bundle: .module) }, action: action, leading: leading)
    }
}

extension PanelActionRow where Leading == PanelChipSpace {
    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.init(title: title, action: action) { PanelChipSpace() }
    }
}

extension PanelDropList {
    init(title: LocalizedStringKey, @ViewBuilder content: () -> Content, drop: @escaping ([String]) -> Bool) {
        self.init(title: Text(title, bundle: .module), content: content, drop: drop)
    }
}

extension PanelAppWords {
    static var punkto: Self {
        Self(
            appCount: { Text("\($0) Apps", bundle: .module) },
            moveUp: Text("Move Up", bundle: .module),
            moveDown: Text("Move Down", bundle: .module),
            moveLeft: Text("Move Left", bundle: .module),
            moveRight: Text("Move Right", bundle: .module),
            showAsIcons: Text("Show as Icons", bundle: .module),
            showAsList: Text("Show as List", bundle: .module),
            keepOpen: Text("Keep Open", bundle: .module),
            unpinAndClose: Text("Unpin and Close", bundle: .module)
        )
    }
}

extension PanelAppRow where Icon == AppIconView, Accessory == EmptyView {
    init(app: HideableApp, actions: PanelAppActions) {
        self.init(name: app.name, actions: actions, words: .punkto) { AppIconView(app: app) }
    }
}

extension PanelAppIcon where Icon == AppIconView, Badge == EmptyView {
    init(app: HideableApp, actions: PanelAppActions, grid: PanelIconGrid) {
        self.init(name: app.name, actions: actions, words: .punkto, grid: grid) { AppIconView(app: app) }
    }
}

/// An app's own icon, or the generic app icon when the app can't be found.
struct AppIconView: View {
    let app: HideableApp

    var body: some View {
        Group {
            if app.isSystem {
                Image(systemName: Self.symbol(for: app.name))
                    .resizable()
                    .scaledToFit()
                    .padding(2)
                    .foregroundStyle(.secondary)
            } else {
                Image(nsImage: Self.icon(for: app.bundleID)).resizable()
            }
        }
        .frame(width: PanelMetrics.appIcon, height: PanelMetrics.appIcon)
        .accessibilityHidden(true)
    }

    /// A symbol for one of Apple's items, by the name the item answers to.
    private static let symbols = [
        "wi-fi": "wifi", "wifi": "wifi", "bluetooth": "dot.radiowaves.left.and.right", "battery": "battery.75percent",
        "clock": "clock", "sound": "speaker.wave.2", "display": "display", "focus": "moon", "control center": "switch.2",
        "spotlight": "magnifyingglass", "siri": "waveform", "airdrop": "dot.radiowaves.forward", "user": "person.crop.circle",
        "vpn": "network.badge.shield.half.filled", "input": "keyboard", "time machine": "clock.arrow.circlepath",
    ]

    static func symbol(for name: String) -> String {
        let lowercased = name.lowercased()
        return symbols.first { lowercased.contains($0.key) }?.value ?? "square.dashed"
    }

    private static func icon(for bundleID: String) -> NSImage {
        let workspace = NSWorkspace.shared
        guard let url = workspace.urlForApplication(withBundleIdentifier: bundleID) else {
            return workspace.icon(for: .applicationBundle)
        }
        return workspace.icon(forFile: url.path)
    }
}
