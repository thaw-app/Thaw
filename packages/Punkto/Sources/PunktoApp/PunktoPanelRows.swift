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

// The rows the panel is built from, styled after the menu bar's own panels (Wi-Fi, Battery).
// Spacing comes from ThawSpacing and secondary text from ThawInk, so the panel shares Thaw's scale.

/// The panel's measurements that aren't spacing.
enum PanelMetrics {
    static let width: CGFloat = 300
    /// The round chip a setting's symbol sits in.
    static let chip: CGFloat = 24
    static let appIcon: CGFloat = 20
    /// Where a row's text starts when the row has a chip or an icon before it.
    static let textInset = chip + ThawSpacing.base
    /// Past this height the app lists scroll, so the panel stays on screen.
    static let listHeight: CGFloat = 340
    /// An empty list stays tall enough to drop onto.
    static let dropTargetHeight: CGFloat = 52
}

/// The capsule behind a row: under the pointer, while pressed, or when selected.
struct RowHighlight: View {
    var isHovered = false
    var isPressed = false
    var isSelected = false
    var isFocused = false
    /// No inset makes a square icon's capsule a circle.
    var horizontalInset = ThawSpacing.compact

    var body: some View {
        Capsule(style: .continuous)
            .fill(fill)
            .overlay {
                // The keyboard's position, in the system's focus colour.
                Capsule(style: .continuous)
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                    .opacity(isFocused ? 1 : 0)
            }
            .padding(.horizontal, horizontalInset)
    }

    private var fill: Color {
        if isSelected {
            // The system's selection colour reads with every accent, Yellow and Graphite included.
            return Color(nsColor: .selectedContentBackgroundColor)
        }
        return Color.primary.opacity(isPressed ? 0.14 : isHovered ? 0.08 : 0)
    }
}

/// A row that acts when clicked: highlighted under the pointer and darker while pressed.
private struct PanelRowButtonStyle: ButtonStyle {
    let isHovered: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RowHighlight(isHovered: isHovered, isPressed: configuration.isPressed))
    }
}

private extension View {
    func panelRowPadding() -> some View {
        padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.tight)
    }
}

/// A symbol in a round chip: colored while its setting is on, neutral otherwise. A colored chip
/// always means on, or, in orange, a warning.
struct PanelIcon: View {
    let systemName: String
    var color: Color = .accentColor
    var isActive = true

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 12))
            .foregroundStyle(isActive ? Color.white : Color.primary)
            .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
            .background(Circle().fill(isActive ? color : Color.primary.opacity(0.1)))
    }
}

/// A small caption above a group of rows.
struct PanelSectionHeader: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.callout.weight(.semibold))
            .foregroundStyle(ThawInk.supporting)
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.hairline)
    }
}

struct PanelDivider: View {
    var body: some View {
        Divider()
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.compact)
    }
}

/// A row that switches something on or off when clicked anywhere, with a switch at the end.
struct PanelSwitchRow<Leading: View>: View {
    let title: Text
    @Binding var isOn: Bool
    @ViewBuilder var leading: Leading
    @State private var isHovered = false

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: ThawSpacing.base) {
                leading
                title
                    .lineLimit(2)
                    .truncationMode(.tail)
                Spacer(minLength: ThawSpacing.base)
                Toggle(isOn: $isOn) { title }
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.mini)
                    .allowsHitTesting(false)
            }
            .panelRowPadding()
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelRowButtonStyle(isHovered: isHovered))
        .onHover { isHovered = $0 }
        .accessibilityRepresentation {
            Toggle(isOn: $isOn) { title }
        }
    }
}

/// A row that runs an action, like a menu item. Without a chip its text still starts where the
/// other rows' text does, so the panel keeps one text column.
struct PanelActionRow<Leading: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    let action: () -> Void
    @ViewBuilder var leading: Leading
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: ThawSpacing.base) {
                leading
                VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                    Text(title)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(ThawInk.supporting)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .panelRowPadding()
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelRowButtonStyle(isHovered: isHovered))
        .onHover { isHovered = $0 }
    }
}

/// A row that opens a page in place of the lists.
struct PanelPageRow: View {
    let title: LocalizedStringKey
    let systemImage: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: ThawSpacing.base) {
                PanelIcon(systemName: systemImage, isActive: false)
                Text(title)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ThawInk.supporting)
                    .accessibilityHidden(true)
            }
            .panelRowPadding()
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelRowButtonStyle(isHovered: isHovered))
        .onHover { isHovered = $0 }
    }
}

/// A page's title, which goes back to the lists.
struct PanelBackRow: View {
    let title: LocalizedStringKey
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: ThawSpacing.base) {
                Image(systemName: "chevron.left")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(ThawInk.supporting)
                    .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
                Text(title)
                    .font(.headline)
                Spacer(minLength: 0)
            }
            .panelRowPadding()
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelRowButtonStyle(isHovered: isHovered))
        .onHover { isHovered = $0 }
        .help("Back")
        .accessibilityLabel(Text("Back to Apps"))
        .accessibilityHint(Text(title))
    }
}

/// The room a chip takes, for a row without one, so its text lines up with the rest.
struct PanelChipSpace: View {
    var body: some View {
        Color.clear.frame(width: PanelMetrics.chip, height: 1)
    }
}

extension PanelActionRow where Leading == PanelChipSpace {
    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.init(title: title, action: action) { PanelChipSpace() }
    }
}

/// The Visible or Hidden list: its header, its rows and the space around them all take a drop
/// of apps dragged from the other list.
struct PanelDropList<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: Content
    /// Receives the dropped apps' bundle IDs.
    let drop: ([String]) -> Void
    @State private var isTargeted = false

    /// Joins the bundle IDs of a drag that carries several apps.
    static var separator: Character {
        "\n"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelSectionHeader(title: title)
            content
        }
        .padding(.bottom, ThawSpacing.tight)
        .frame(maxWidth: .infinity, minHeight: PanelMetrics.dropTargetHeight, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: ThawRadius.card, style: .continuous)
                .strokeBorder(Color.accentColor, lineWidth: 2)
                .opacity(isTargeted ? 1 : 0)
                .padding(.horizontal, ThawSpacing.tight)
        )
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { payloads, _ in
            drop(payloads.flatMap { $0.split(separator: Self.separator).map(String.init) })
            return true
        } isTargeted: {
            isTargeted = $0
        }
    }
}

/// An app in the Visible or Hidden list, selected with Thaw's Layout clicks or the arrow keys. It moves
/// by drag with the rest of the selection, Return, its context menu or its accessibility action.
struct PanelAppRow: View {
    let app: HideableApp
    let actions: PanelAppActions
    @State private var isHovered = false
    @State private var isTargeted = false

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            AppIconView(app: app)
                .frame(width: PanelMetrics.chip)
            Text(verbatim: app.name)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: ThawSpacing.base)
        }
        .foregroundStyle(textStyle)
        .panelRowPadding()
        .contentShape(Rectangle())
        .background(RowHighlight(isHovered: isHovered, isSelected: actions.isSelected, isFocused: actions.isFocused))
        .onHover { isHovered = $0 }
        .onTapGesture {
            let flags = NSEvent.modifierFlags
            actions.select(LayoutSelection.Click(command: flags.contains(.command), shift: flags.contains(.shift)))
        }
        .draggable(actions.moving.joined(separator: String(PanelDropList<EmptyView>.separator))) {
            if actions.moving.count > 1 {
                Text("\(actions.moving.count) Apps")
            } else {
                HStack(spacing: ThawSpacing.base) {
                    AppIconView(app: app)
                    Text(verbatim: app.name)
                }
            }
        }
        .overlay(alignment: .top) {
            // Where the dragged apps will land: just above this row.
            Capsule()
                .fill(Color.accentColor)
                .frame(height: 2)
                .padding(.horizontal, ThawSpacing.tight)
                .offset(y: -1)
                .opacity(isTargeted ? 1 : 0)
        }
        .dropDestination(for: String.self) { payloads, _ in
            actions.reorder(payloads.flatMap { $0.split(separator: PanelDropList<EmptyView>.separator).map(String.init) })
            return true
        } isTargeted: {
            isTargeted = $0
        }
        .contextMenu {
            Button(actions.moveTitle, action: actions.move)
                .disabled(app.isSystem)
            Divider()
            Button("Move Up") { actions.nudge(-1) }
            Button("Move Down") { actions.nudge(1) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(actions.isSelected ? .isSelected : [])
        .accessibilityAction(named: Text(actions.moveTitle), actions.move)
    }

    private var textStyle: AnyShapeStyle {
        if actions.isSelected {
            AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor))
        } else {
            AnyShapeStyle(.primary)
        }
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

    private static func symbol(for name: String) -> String {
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
