//
//  LeadingBarView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

struct LeadingBarView: View {
    static let nameFont = NSFont.menuBarFont(ofSize: 12)
    static let namePadding: CGFloat = 7
    static let menuSymbolWidth: CGFloat = 14
    static let maxNameWidth: CGFloat = 120

    let fit: LeadingBarFit
    let profiles: [ProfileMetadata]
    let activeProfileID: UUID?
    let shortcuts: [CustomItemAction]
    /// Bright bars take black ink; nil follows the system appearance.
    let isBarBright: Bool?
    let resolver: CustomItemActionResolver
    let applyProfile: (UUID) -> Void
    let run: (CustomItemAction) -> Void

    var body: some View {
        HStack(spacing: LeadingBarFit.spacing) {
            switch fit.profiles {
            case .names:
                ForEach(profiles) { profile in
                    profileButton(profile)
                }
            case .menu:
                profileMenu
            case .none:
                EmptyView()
            }
            ForEach(shortcuts.prefix(fit.shortcutCount)) { shortcut in
                shortcutButton(shortcut)
            }
        }
        .padding(.horizontal, LeadingBarFit.padding)
        .frame(width: fit.width)
        .frame(maxHeight: .infinity)
        .foregroundStyle(isBarBright.map { $0 ? Color.black : .white } ?? .primary)
    }

    static func nameWidth(_ name: String) -> CGFloat {
        let text = (name as NSString).size(withAttributes: [.font: nameFont]).width.rounded(.up)
        return min(text + 1, maxNameWidth) + namePadding * 2
    }

    static func menuWidth(activeName: String?) -> CGFloat {
        activeName.map { nameWidth($0) + menuSymbolWidth } ?? LeadingBarFit.shortcutWidth
    }

    private var activeProfile: ProfileMetadata? {
        profiles.first { $0.id == activeProfileID }
    }

    private func profileButton(_ profile: ProfileMetadata) -> some View {
        let isActive = profile.id == activeProfileID
        return Button {
            applyProfile(profile.id)
        } label: {
            Text(verbatim: profile.name)
                .font(Font(Self.nameFont))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: Self.nameWidth(profile.name) - Self.namePadding * 2)
                .padding(.horizontal, Self.namePadding)
                .frame(height: 18)
                .background(.foreground.opacity(isActive ? 0.2 : 0), in: Capsule(style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(verbatim: profile.name))
        .thawSelectionCue(isSelected: isActive, in: Capsule(style: .continuous))
    }

    private var profileMenu: some View {
        Menu {
            ForEach(profiles) { profile in
                Toggle(isOn: Binding(get: { profile.id == activeProfileID }, set: { _ in applyProfile(profile.id) })) {
                    Text(verbatim: profile.name)
                }
            }
        } label: {
            HStack(spacing: 0) {
                if let activeProfile {
                    Text(verbatim: activeProfile.name)
                        .font(Font(Self.nameFont))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .frame(width: Self.menuSymbolWidth)
                } else {
                    Image(systemName: "person.crop.rectangle.stack")
                }
            }
            .frame(width: Self.menuWidth(activeName: activeProfile?.name), height: 18)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel("Profiles")
        .accessibilityValue(Text(verbatim: activeProfile?.name ?? ""))
    }

    private func shortcutButton(_ shortcut: CustomItemAction) -> some View {
        Button {
            run(shortcut)
        } label: {
            shortcutIcon(shortcut)
                .frame(width: LeadingBarFit.shortcutWidth, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(verbatim: shortcut.menuTitle))
        .accessibilityLabel(Text(verbatim: shortcut.menuTitle))
    }

    @ViewBuilder
    private func shortcutIcon(_ shortcut: CustomItemAction) -> some View {
        switch resolver.target(for: shortcut) {
        case let .application(url):
            fileIcon(url)
        case let .url(url) where url.isFileURL:
            fileIcon(url)
        case .url:
            Image(systemName: "link")
        case .shortcut:
            Image(systemName: "square.2.layers.3d")
        case nil:
            Image(systemName: "questionmark.app.dashed")
        }
    }

    private func fileIcon(_ url: URL) -> some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false)))
            .resizable()
            .frame(width: 17, height: 17)
    }
}
