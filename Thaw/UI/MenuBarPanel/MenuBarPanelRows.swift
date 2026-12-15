//
//  MenuBarPanelRows.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

// The pieces Thaw's icon pane and Punkto's panel are built from, styled after the menu bar's own panels
// (Wi-Fi, Battery). Punkto compiles this file through a link in packages/Punkto/Sources/PunktoApp/Shared,
// so it holds no text: rows take their words as Text, from each app's own string catalog.

/// The panel's measurements that aren't spacing.
nonisolated enum PanelMetrics {
    static let width: CGFloat = 300
    /// The round chip a setting's symbol sits in.
    static let chip: CGFloat = 24
    static let appIcon: CGFloat = 20
    /// Where a row's text starts when the row has a chip or an icon before it.
    static let textInset = chip + ThawSpacing.base
    /// Past this height the lists scroll, so the panel stays on screen, unless the screen has room for more.
    static let listHeight: CGFloat = 340
    /// The panel's coordinate space, which the lists measure the rest of the panel in.
    static let panelSpace = "MenuBarPanel"
    /// The bar under a sidebar's cards, and the round buttons in it, at the default text size.
    static let barHeight: CGFloat = 40
    static let barButton: CGFloat = 28

    /// How tall the lists may grow before they scroll: the room under the item less the rest of the panel,
    /// or nil while that's no more than the default.
    static func roomyListHeight(room: CGFloat?, rest: CGFloat?) -> CGFloat? {
        guard let room, let rest, room - rest > listHeight else { return nil }
        return room - rest
    }

    /// The lists' height, nil for their own, and whether they scroll. Filling, as in a sidebar, they take all the
    /// room the rest of the panel leaves, however short their content, and never less than dropTargetHeight.
    static func listSizing(room: CGFloat?, rest: CGFloat?, listsHeight: CGFloat?, scrollsByCount: Bool, fills: Bool) -> (height: CGFloat?, scrolls: Bool) {
        if fills, let room, let rest {
            let height = max(room - rest, dropTargetHeight)
            return (height, listsHeight.map { $0 > height } ?? scrollsByCount)
        }
        let roomy = roomyListHeight(room: room, rest: rest)
        let scrolls = if let roomy, let listsHeight { listsHeight > roomy } else { scrollsByCount }
        return (scrolls ? roomy ?? listHeight : nil, scrolls)
    }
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
struct PanelRowButtonStyle: ButtonStyle {
    let isHovered: Bool
    var isFocused = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RowHighlight(isHovered: isHovered, isPressed: configuration.isPressed, isFocused: isFocused))
    }
}

extension View {
    func panelRowPadding() -> some View {
        padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.tight)
    }
}

/// Where a panel's small control sits: at the end of a row, or as a round button in the bar under a sidebar's cards.
enum PanelToolPlace {
    case inline, bar
}

struct PanelToolChrome: ViewModifier {
    let place: PanelToolPlace
    /// Where the keyboard is, for a bar the arrow keys move through.
    var isFocused = false
    @ThawScaledMetric private var side = PanelMetrics.barButton
    @State private var isHovered = false

    func body(content: Content) -> some View {
        switch place {
        case .inline:
            content.padding(.trailing, ThawSpacing.tight)
        case .bar:
            content
                .frame(width: side, height: side)
                .contentShape(Circle())
                .background(RowHighlight(isHovered: isHovered, isFocused: isFocused, horizontalInset: 0))
                .modifier(PointerHover(isHovering: $isHovered))
        }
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

struct PanelDivider: View {
    var body: some View {
        Divider()
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.compact)
    }
}

/// The room a chip takes, for a row without one, so its text lines up with the rest.
struct PanelChipSpace: View {
    var body: some View {
        Color.clear.frame(width: PanelMetrics.chip, height: 1)
    }
}

/// A small caption above a group of rows.
struct PanelSectionHeader: View {
    let title: Text

    var body: some View {
        title
            .font(.callout.weight(.semibold))
            .foregroundStyle(ThawInk.supporting)
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.hairline)
    }
}

/// A row that runs an action, like a menu item. Without a chip its text still starts where the
/// other rows' text does, so the panel keeps one text column.
struct PanelActionRow<Leading: View>: View {
    let title: Text
    var subtitle: Text?
    /// Text at the row's end, such as a keyboard shortcut or a count.
    var accessory: Text?
    var isFocused = false
    let action: () -> Void
    @ViewBuilder var leading: Leading
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: ThawSpacing.base) {
                leading
                VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                    title
                    if let subtitle {
                        subtitle
                            .font(.caption)
                            .foregroundStyle(ThawInk.supporting)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                if let accessory {
                    accessory
                        .foregroundStyle(ThawInk.supporting)
                        .monospacedDigit()
                }
            }
            .panelRowPadding()
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelRowButtonStyle(isHovered: isHovered, isFocused: isFocused))
        .modifier(PointerHover(isHovering: $isHovered))
    }
}

/// A row that opens a page in place of the panel's main content.
struct PanelPageRow: View {
    let title: Text
    let systemImage: String
    var isFocused = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: ThawSpacing.base) {
                PanelIcon(systemName: systemImage, isActive: false)
                title
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ThawInk.supporting)
                    .accessibilityHidden(true)
            }
            .panelRowPadding()
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelRowButtonStyle(isHovered: isHovered, isFocused: isFocused))
        .modifier(PointerHover(isHovering: $isHovered))
    }
}

/// A page's title, which goes back to the main content.
struct PanelBackRow: View {
    let title: Text
    /// The pointer's tooltip.
    let help: Text
    /// What VoiceOver calls the row; the title becomes its hint.
    let label: Text
    var isFocused = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: ThawSpacing.base) {
                Image(systemName: "chevron.left")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(ThawInk.supporting)
                    .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
                title
                    .font(.headline)
                Spacer(minLength: 0)
            }
            .panelRowPadding()
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelRowButtonStyle(isHovered: isHovered, isFocused: isFocused))
        .modifier(PointerHover(isHovering: $isHovered))
        .help(help)
        .accessibilityLabel(label)
        .accessibilityHint(title)
    }
}

/// A row that switches something on or off when clicked anywhere, with a switch at the end.
struct PanelSwitchRow<Leading: View>: View {
    let title: Text
    var subtitle: Text?
    @Binding var isOn: Bool
    /// Where the keyboard is, for a panel that moves through its rows with the arrow keys.
    var isFocused = false
    @ViewBuilder var leading: Leading
    @State private var isHovered = false

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: ThawSpacing.base) {
                leading
                VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                    title
                        .lineLimit(2)
                        .truncationMode(.tail)
                    if let subtitle {
                        subtitle
                            .font(.caption)
                            .foregroundStyle(ThawInk.supporting)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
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
        .buttonStyle(PanelRowButtonStyle(isHovered: isHovered, isFocused: isFocused))
        .modifier(PointerHover(isHovering: $isHovered))
        .accessibilityRepresentation {
            if let subtitle {
                Toggle(isOn: $isOn) { title }
                    .accessibilityHint(subtitle)
            } else {
                Toggle(isOn: $isOn) { title }
            }
        }
    }
}

/// The pin, at the top of a panel or in a sidebar's bar. Pinned, the panel stays open through clicks elsewhere
/// until Escape, the pin or its menu bar item closes it. VoiceOver hears a switch.
struct PanelPinToggle: View {
    @Binding var isPinned: Bool
    let words: PanelAppWords
    var place = PanelToolPlace.inline
    var isFocused = false

    var body: some View {
        Button {
            isPinned.toggle()
        } label: {
            Image(systemName: isPinned ? "pin.fill" : "pin")
                .font(.callout)
                .foregroundStyle(isPinned ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(ThawInk.supporting))
                .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isPinned ? words.unpinAndClose : words.keepOpen)
        .accessibilityRepresentation {
            Toggle(isOn: $isPinned) { words.keepOpen }
        }
        .modifier(PanelToolChrome(place: place, isFocused: isFocused))
    }
}

/// The lists at their own height while the panel fits under its item, scrolling past that. Until the panel
/// is measured, or on a screen without room for more, they scroll past the caller's row count at the default height.
struct PanelListArea<Lists: View>: View {
    let scrollsByCount: Bool
    let room: CGFloat?
    /// The row the keyboard is on, by its view ID, which the list scrolls to.
    let focusedApp: String?
    /// Takes all the room the rest of the panel leaves, as in a sidebar.
    var fills = false
    @ViewBuilder let lists: Lists

    @State private var listsHeight: CGFloat?
    /// The panel's height outside the lists: everything above and below them.
    @State private var restHeight: CGFloat?

    var body: some View {
        let sizing = PanelMetrics.listSizing(room: room, rest: restHeight, listsHeight: listsHeight, scrollsByCount: scrollsByCount, fills: fills)
        Group {
            if sizing.scrolls {
                ScrollViewReader { scroller in
                    ScrollView {
                        measuredLists
                    }
                    // The arrow keys can move past the visible part; the list follows them.
                    .onChange(of: focusedApp) { _, focused in
                        guard let focused else { return }
                        scroller.scrollTo(focused)
                    }
                }
                .frame(height: sizing.height)
            } else {
                measuredLists
                    .frame(height: sizing.height, alignment: .top)
            }
        }
        // One reading gives both heights, so the rest stays the same while the lists grow.
        .onGeometryChange(for: CGFloat?.self) { proxy in
            proxy.bounds(of: .named(PanelMetrics.panelSpace)).map { $0.height - proxy.size.height }
        } action: { rest in
            restHeight = rest
        }
    }

    private var measuredLists: some View {
        lists.onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
            listsHeight = height
        }
    }
}
