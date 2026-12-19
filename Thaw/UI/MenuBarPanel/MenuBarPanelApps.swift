//
//  MenuBarPanelApps.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawBar
import ThawUI

// The app lists Thaw's icon pane and Punkto's panel share: lists that take drops, and apps as rows or icons
// that select with Layout's clicks, drag and move. Punkto compiles this file through a link in
// packages/Punkto/Sources/PunktoApp/Shared, so it holds no text: the words come in as Text from each app's catalog.

/// How a panel lists its apps.
nonisolated enum PanelAppListLayout: String, CaseIterable, Equatable {
    /// One app per row, with its name.
    case list
    /// Icons left to right in menu bar order, wrapping, with the name on hover.
    case icons
}

/// The words the app views show, from the catalog of the app that draws them.
struct PanelAppWords {
    /// A drag's preview when it carries several apps.
    let appCount: (Int) -> Text
    let moveUp: Text
    let moveDown: Text
    let moveLeft: Text
    let moveRight: Text
    let showAsIcons: Text
    let showAsList: Text
    /// The pin's name, and its tooltip while unpinned.
    let keepOpen: Text
    let unpinAndClose: Text
    /// The context menu's entry for PanelAppActions.open, in a panel that has one.
    var open: Text?
}

/// A move an app's context menu and VoiceOver offer after its main one.
struct PanelAppMove: Identifiable {
    let title: String
    let action: () -> Void

    var id: String {
        title
    }
}

/// What an app in the panel shows and does, the same as a row or as an icon.
struct PanelAppActions {
    let isSelected: Bool
    let isFocused: Bool
    /// The apps dragging this one carries: the whole selection when it's in it.
    let moving: [String]
    let moveTitle: String
    /// Why the app can't take its main move, or nil when it can.
    let lockReason: String?
    /// The badge on the app's Dock icon, such as an unread count.
    var badge: String?
    /// Moves to other lists, after the main one. Punkto has two lists, so none.
    var otherMoves: [PanelAppMove] = []
    let select: (LayoutSelection.Click) -> Void
    let move: () -> Void
    /// Reorders: the apps dropped on this one go in its list, before it. False when none of them could go,
    /// so the drag slides back.
    let reorder: ([String]) -> Bool
    let nudge: (Int) -> Void
    /// Runs as a drag of the app begins.
    var dragStarted: () -> Void = { /* Nothing watches drags. */ }
    /// Opens the app's menu bar item: the context menu's first entry and VoiceOver's default press. Nil in a panel
    /// whose apps don't open, where that press is the click's.
    var open: (() -> Void)?

    var canMove: Bool {
        lockReason == nil
    }

    /// Splits a drag's payloads into the app IDs it carries.
    static func ids(in payloads: [String]) -> [String] {
        payloads.flatMap { $0.split(separator: PanelDropList<EmptyView>.separator).map(String.init) }
    }

    /// The payload a drag of these apps carries.
    var payload: String {
        moving.joined(separator: String(PanelDropList<EmptyView>.separator))
    }

    /// The payload for a drag that begins now, which a drag asks for as it starts.
    func startDrag() -> String {
        dragStarted()
        return payload
    }
}

/// A list of apps: its header, its rows and the space around them all take a drop of apps dragged from another list.
struct PanelDropList<Content: View>: View {
    let title: Text
    @ViewBuilder var content: Content
    /// Receives the dropped apps' IDs. False when none of them could go, so the drag slides back.
    let drop: ([String]) -> Bool

    /// Joins the IDs of a drag that carries several apps.
    static var separator: Character {
        "\n"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelSectionHeader(title: title)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(.bottom, ThawSpacing.tight)
        .frame(maxWidth: .infinity, minHeight: PanelMetrics.dropTargetHeight, alignment: .topLeading)
        .modifier(PanelDropTarget(shape: RoundedRectangle(cornerRadius: ThawRadius.card, style: .continuous), inset: ThawSpacing.tight, drop: drop))
    }
}

/// Takes a drop of apps dragged from another list anywhere in its frame, outlined in shape while they hover over it.
struct PanelDropTarget<Outline: InsettableShape>: ViewModifier {
    let shape: Outline
    var inset: CGFloat = 0
    /// Lights the target a little while a drag it can take is under way.
    var isLit = false
    /// Told when a drag comes over the target and when it leaves.
    var targeted: (Bool) -> Void = { _ in /* Nothing else follows the drag. */ }
    /// Receives the dropped apps' IDs. False when none of them could go, so the drag slides back.
    let drop: ([String]) -> Bool
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    shape.fill(Color.accentColor.opacity(0.08))
                        .opacity(isLit ? 1 : 0)
                    shape.strokeBorder(Color.accentColor, lineWidth: 2)
                        .opacity(isTargeted ? 1 : 0)
                }
                .padding(.horizontal, inset)
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .dropDestination(for: String.self) { payloads, _ in
                drop(PanelAppActions.ids(in: payloads))
            } isTargeted: {
                isTargeted = $0
                targeted($0)
            }
    }
}

/// An app in a list, selected with Thaw's Layout clicks or the arrow keys. It moves by drag with the rest of
/// the selection, its context menu or its accessibility actions. Accessory sits at the row's end.
struct PanelAppRow<Icon: View, Accessory: View>: View {
    let name: String
    let actions: PanelAppActions
    let words: PanelAppWords
    @ViewBuilder let icon: () -> Icon
    @ViewBuilder let accessory: () -> Accessory
    @State private var isHovered = false
    @State private var isTargeted = false

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            icon()
                .frame(width: PanelMetrics.chip)
            Text(verbatim: name)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: ThawSpacing.base)
            actions.badge.map(ThawBarItemBadge.init(label:))
            accessory()
        }
        .foregroundStyle(PanelAppStyle.text(actions))
        .panelRowPadding()
        .contentShape(Rectangle())
        .background(RowHighlight(isHovered: isHovered, isSelected: actions.isSelected, isFocused: actions.isFocused))
        .modifier(PointerHover(isHovering: $isHovered))
        .onTapGesture {
            actions.select(PanelAppStyle.click())
        }
        .draggable(actions.startDrag()) {
            PanelDragPreview(name: name, count: actions.moving.count, words: words, icon: icon)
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
            actions.reorder(PanelAppActions.ids(in: payloads))
        } isTargeted: {
            isTargeted = $0
        }
        .contextMenu {
            PanelAppMenu(actions: actions, open: words.open, earlier: words.moveUp, later: words.moveDown)
        }
        .help(actions.lockReason ?? "")
        .accessibilityElement(children: .combine)
        .modifier(PanelAppAccessibility(actions: actions))
    }
}

/// An app in the icon layout: its icon, with its name on hover. It selects, drags, takes drops and moves the
/// same way a row does. Badge sits on the icon's lower corner, the app's Dock badge on its upper one. A PanelIconGridView draws the hover.
struct PanelAppIcon<Icon: View, Badge: View>: View {
    let name: String
    let actions: PanelAppActions
    let words: PanelAppWords
    /// The grid the icon sits on in a PanelIconGridLayout, and how many of its cells it takes.
    var grid = PanelIconGrid.underIcon
    var span = 1
    @ViewBuilder let icon: () -> Icon
    @ViewBuilder let badge: () -> Badge
    @State private var isTargeted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        icon()
            .frame(width: grid.width(of: span), height: grid.side)
            .overlay(alignment: .bottomTrailing) {
                badge()
            }
            .overlay(alignment: .topTrailing) {
                actions.badge.map(ThawBarItemBadge.init(label:))
            }
            .background(RowHighlight(isSelected: actions.isSelected, isFocused: actions.isFocused, horizontalInset: 0))
            .contentShape(Rectangle())
            .help(actions.lockReason.map { "\(name)\n\($0)" } ?? name)
            .onTapGesture {
                actions.select(PanelAppStyle.click())
            }
            .draggable(actions.startDrag()) {
                PanelDragPreview(name: name, count: actions.moving.count, words: words, icon: icon)
            }
            .overlay(alignment: .leading) {
                // Where the dragged apps will land: just before this icon, in the gap the grid opens for them.
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: 2)
                    .padding(.vertical, ThawSpacing.tight)
                    .offset(x: -1 - PanelIconGrid.gap / 2 - (reduceMotion ? 0 : PanelIconGrid.part))
                    .opacity(isTargeted ? 1 : 0)
            }
            .dropDestination(for: String.self) { payloads, _ in
                actions.reorder(PanelAppActions.ids(in: payloads))
            } isTargeted: { targeted in
                withThawAnimation(ThawMotion.settle) {
                    isTargeted = targeted
                }
            }
            .contextMenu {
                PanelAppMenu(actions: actions, open: words.open, earlier: words.moveLeft, later: words.moveRight)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: name))
            .accessibilityAddTraits(actions.isSelected ? [.isButton, .isSelected] : .isButton)
            .modifier(PanelAppAccessibility(actions: actions))
            .layoutValue(key: PanelIconSpan.self, value: span)
            .layoutValue(key: PanelIconDropTarget.self, value: isTargeted)
    }
}

/// The switch between a list and icons, at the end of the first list's header or in a sidebar's bar. It shows the
/// layout it switches to.
struct PanelLayoutToggle: View {
    @Binding var layout: PanelAppListLayout
    let words: PanelAppWords
    var place = PanelToolPlace.inline
    var isFocused = false

    var body: some View {
        let next: PanelAppListLayout = layout == .list ? .icons : .list
        let title = next == .icons ? words.showAsIcons : words.showAsList
        Button {
            layout = next
        } label: {
            Image(systemName: next == .icons ? "square.grid.3x3" : "list.bullet")
                .font(.callout)
                .foregroundStyle(ThawInk.supporting)
                .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .modifier(PanelToolChrome(place: place, isFocused: isFocused))
    }
}

/// What a drag shows: the app, or how many apps it carries.
private struct PanelDragPreview<Icon: View>: View {
    let name: String
    let count: Int
    let words: PanelAppWords
    let icon: () -> Icon

    var body: some View {
        if count > 1 {
            words.appCount(count)
        } else {
            HStack(spacing: ThawSpacing.base) {
                icon()
                Text(verbatim: name)
            }
        }
    }
}

/// An app's context menu: Open where the app opens, its moves, then a step either way along its list.
private struct PanelAppMenu: View {
    let actions: PanelAppActions
    let open: Text?
    let earlier: Text
    let later: Text

    var body: some View {
        if let action = actions.open, let open {
            Button(action: action, label: { open })
            Divider()
        }
        Button(actions.moveTitle, action: actions.move)
            .disabled(!actions.canMove)
        ForEach(actions.otherMoves) { move in
            Button(move.title, action: move.action)
        }
        Divider()
        Button(action: { actions.nudge(-1) }, label: { earlier })
        Button(action: { actions.nudge(1) }, label: { later })
    }
}

/// VoiceOver hears why an app stays, that it's selected, and its moves as actions, the main one first. Where the app
/// opens, its default press opens it.
private struct PanelAppAccessibility: ViewModifier {
    let actions: PanelAppActions

    func body(content: Content) -> some View {
        // VoiceOver lists the action added last first.
        let described = content
            .accessibilityHint(Text(verbatim: actions.lockReason ?? ""))
            .accessibilityValue(Text(verbatim: actions.badge ?? ""), isEnabled: actions.badge != nil)
            .accessibilityAddTraits(actions.isSelected ? .isSelected : [])
            .accessibilityActions {
                ForEach(actions.otherMoves) { move in
                    Button(move.title, action: move.action)
                }
            }
            .accessibilityAction(named: Text(actions.moveTitle), actions.move)
        if let open = actions.open {
            described.accessibilityAction(.default, open)
        } else {
            described
        }
    }
}

private enum PanelAppStyle {
    /// A click with the modifiers held now, by Layout's rules.
    static func click() -> LayoutSelection.Click {
        let flags = NSEvent.modifierFlags
        return LayoutSelection.Click(command: flags.contains(.command), shift: flags.contains(.shift))
    }

    /// An app that can't take its main move reads as supporting text, as a disabled control would.
    static func text(_ actions: PanelAppActions) -> AnyShapeStyle {
        if actions.isSelected {
            AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor))
        } else if !actions.canMove {
            AnyShapeStyle(ThawInk.supporting)
        } else {
            AnyShapeStyle(.primary)
        }
    }
}

extension PanelAppRow where Accessory == EmptyView {
    init(name: String, actions: PanelAppActions, words: PanelAppWords, @ViewBuilder icon: @escaping () -> Icon) {
        self.init(name: name, actions: actions, words: words, icon: icon) { EmptyView() }
    }
}

extension PanelAppIcon where Badge == EmptyView {
    init(name: String, actions: PanelAppActions, words: PanelAppWords, grid: PanelIconGrid, @ViewBuilder icon: @escaping () -> Icon) {
        self.init(name: name, actions: actions, words: words, grid: grid, icon: icon) { EmptyView() }
    }
}
