//
//  MenuBarPanelCards.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

// The sidebar's cards: glass cards one under another, hung from the menu bar, with a bar under the last.
// Written to be shared with Punkto's panel like the other files here, so it holds no text: titles come in as Text.

nonisolated extension PanelMetrics {
    /// Between two cards, and between the last card and the bar under it.
    static let cardGap = ThawSpacing.row
    static let cardRadius = ThawRadius.panel
    /// Clear room at the column's sides. A card's glass is cut off where it meets the window's edge, which
    /// shows on the round end of a card one row tall.
    static let cardBleed: CGFloat = 4
    static let columnWidth = sidebarWidth + 2 * cardBleed
    static var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
    }

    /// How long a fold takes to settle, which the window waits out before it shrinks.
    static let foldSettle: Duration = .milliseconds(350)
    /// The room a header's chevron takes.
    static let chevron: CGFloat = 12
    /// An empty card's drop area while a drag is under way.
    static let dropAreaHeight: CGFloat = 36

    /// How tall the cards may grow before they scroll: the room under the menu bar less the bar under them.
    /// Nil, without a room, for no limit.
    static func cardsHeight(room: CGFloat?, bar: CGFloat = barHeight) -> CGFloat? {
        room.map { max($0 - bar - cardGap, dropTargetHeight) }
    }
}

/// Which cards are folded, written as one line of text so it keeps in one preference. While a filter runs, a folded
/// card with a match stays open while it has one, unless it is folded again meanwhile. A drag can hold one open too.
nonisolated struct PanelFolds<Card: Hashable & RawRepresentable>: Equatable where Card.RawValue == String {
    private(set) var folded: Set<Card>
    private var heldOpen = Set<Card>()
    private var refolded = Set<Card>()
    /// The folded card a drag rested on, open until the drag ends.
    private(set) var heldForDrag: Card?

    /// The folds as stored, ignoring names no card has.
    init(stored: String? = nil) {
        folded = Set((stored ?? "").split(separator: ",").compactMap { Card(rawValue: String($0)) })
    }

    var stored: String {
        folded.map(\.rawValue).sorted().joined(separator: ",")
    }

    func isFolded(_ card: Card) -> Bool {
        folded.contains(card) && !heldOpen.contains(card) && heldForDrag != card
    }

    /// Opens a folded card, or folds an open one, including one a filter or a drag holds open.
    mutating func toggle(_ card: Card) {
        if isFolded(card) {
            folded.remove(card)
        } else {
            folded.insert(card)
            if heldOpen.remove(card) != nil {
                refolded.insert(card)
            }
            if heldForDrag == card {
                heldForDrag = nil
            }
        }
    }

    /// Holds open the folded cards among matches, the cards the filter finds something in. Nil ends the filter.
    mutating func filter(matches: Set<Card>?) {
        guard let matches else {
            heldOpen = []
            refolded = []
            return
        }
        heldOpen = matches.intersection(folded).subtracting(refolded)
    }

    /// Opens a folded card while a drag rests on it. False when it was open already.
    mutating func holdForDrag(_ card: Card) -> Bool {
        guard isFolded(card) else { return false }
        heldForDrag = card
        return true
    }

    /// The drag ended: the card it held open folds again, unless the drag landed in it, which leaves it open for good.
    mutating func endDrag(landedIn card: Card?) {
        if let held = heldForDrag, held == card {
            folded.remove(held)
        }
        heldForDrag = nil
    }
}

/// How a card folds: whether it is folded, what VoiceOver calls its header, and what folds or opens it.
struct PanelFold {
    let isFolded: Bool
    /// The card's name and whether it is open, in the caller's words.
    let label: Text
    let toggle: () -> Void
}

/// A glass card: a header and its rows unless folded. VoiceOver hears a group named by title.
struct PanelCard<Header: View, Rows: View>: View {
    /// The card's name for VoiceOver; nil for a card without a header.
    let title: Text?
    /// Nil for a card that doesn't fold.
    var fold: PanelFold?
    @ViewBuilder let header: Header
    @ViewBuilder let rows: Rows
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if fold?.isFolded != true {
                // Under Reduce Motion the card jumps and the rows only fade.
                rows.transition(reduceMotion ? AnyTransition.opacity.animation(ThawMotion.reducedFade) : AnyTransition(PanelFoldCover()))
            }
        }
        .padding(.vertical, ThawSpacing.base)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelGlass(in: PanelMetrics.cardShape)
        .accessibilityElement(children: .contain)
        .modifier(PanelCardName(title: title))
    }
}

/// A folding card's rows are covered from the bottom up, at the pace of the card's bottom edge, and uncovered the
/// same way. Fading where they are, they would show through the card's edge as it passes over them.
private struct PanelFoldCover: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.mask(alignment: .top) {
            Rectangle().scaleEffect(y: phase.isIdentity ? 1 : 0, anchor: .top)
        }
    }
}

extension PanelCard where Header == EmptyView {
    /// A card of rows without a header, which doesn't fold.
    init(@ViewBuilder rows: () -> Rows) {
        self.init(title: nil, header: { EmptyView() }, rows: rows)
    }
}

private struct PanelCardName: ViewModifier {
    let title: Text?

    func body(content: Content) -> some View {
        if let title {
            content.accessibilityLabel(title)
        } else {
            content
        }
    }
}

/// A card's first row: its symbol, its title in semibold with a count after it, and a control at its end, such as a
/// switch. On a card that folds, a click anywhere but on that control folds or opens it, and a chevron at the very end
/// turns with the fold. The keyboard can rest on it.
struct PanelCardHeader<Icon: View, Trailing: View>: View {
    let title: Text
    /// A number after the title, such as how many apps the card lists.
    var count: Int?
    /// What VoiceOver hears after the header's name, such as what the count counts.
    var countLabel: Text?
    var isFocused = false
    /// Nil for a card that doesn't fold.
    var fold: PanelFold?
    @ViewBuilder let icon: Icon
    @ViewBuilder let trailing: Trailing
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 0) {
            if let fold {
                Button(action: fold.toggle) {
                    name.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(fold.label)
                .accessibilityValue(countLabel ?? Text(verbatim: ""))
                .accessibilityAddTraits(.isHeader)
            } else {
                name
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
            }
            trailing
            if let fold {
                Button(action: fold.toggle) {
                    PanelFoldChevron(isFolded: fold.isFolded)
                        .padding(.leading, ThawSpacing.base)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // The header already says whether the card is open.
                .accessibilityHidden(true)
            }
        }
        .panelRowPadding()
        .background(RowHighlight(isHovered: isHovered && fold != nil, isFocused: isFocused))
        .modifier(PointerHover(isHovering: $isHovered))
    }

    private var name: some View {
        HStack(spacing: ThawSpacing.base) {
            icon
                .font(ThawType.sidebarSymbol)
                .foregroundStyle(ThawInk.supporting)
                .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.compact) {
                title
                    .font(ThawType.heading)
                    .lineLimit(1)
                if let count {
                    Text(count, format: .number)
                        .font(ThawType.detail)
                        .monospacedDigit()
                        .foregroundStyle(ThawInk.supporting)
                        .accessibilityHidden(true)
                }
            }
            Spacer(minLength: ThawSpacing.base)
        }
    }
}

/// The chevron at a folding card's header: pointing to the side while the card is folded, down while it's open. One
/// symbol turned, so the fold's animation turns it with the card.
private struct PanelFoldChevron: View {
    let isFolded: Bool

    var body: some View {
        Image(systemName: "chevron.right")
            .font(ThawType.micro.weight(.semibold))
            .foregroundStyle(ThawInk.supporting)
            .rotationEffect(.degrees(isFolded ? 0 : 90))
            .frame(width: PanelMetrics.chevron, height: PanelMetrics.chip)
    }
}

/// Where apps dragged over an empty card can be dropped, shown only while a drag is under way.
struct PanelDropArea: View {
    var body: some View {
        RoundedRectangle(cornerRadius: ThawRadius.card, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .foregroundStyle(ThawInk.supporting)
            .frame(height: PanelMetrics.dropAreaHeight)
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.top, ThawSpacing.tight)
            .accessibilityHidden(true)
    }
}

/// The sidebar: cards one under another, as tall as they are, with a bar under the last one. Taller than room, the
/// cards scroll as one column and the bar stays under them.
struct PanelColumn<Cards: View, Bar: View>: View {
    /// The height under the menu bar the column may take, or nil for as tall as the cards are.
    let room: CGFloat?
    /// The keyboard's row by its view ID, which the cards scroll to.
    let focusID: AnyHashable?
    @ViewBuilder let cards: Cards
    @ViewBuilder let bar: Bar
    @ThawScaledMetric private var barHeight = PanelMetrics.barHeight

    var body: some View {
        VStack(spacing: PanelMetrics.cardGap) {
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: PanelMetrics.cardGap) {
                        cards
                    }
                    .padding(.horizontal, PanelMetrics.cardBleed)
                }
                .scrollBounceBehavior(.basedOnSize)
                // A scroll bar that takes room would come and go as a card folds, and squeeze the cards meanwhile.
                .scrollIndicators(.never)
                // As tall as the cards, up to the room, then they scroll.
                .frame(maxHeight: PanelMetrics.cardsHeight(room: room, bar: barHeight))
                .fixedSize(horizontal: false, vertical: true)
                .onChange(of: focusID) { _, id in
                    guard let id else { return }
                    scroller.scrollTo(id)
                }
            }
            bar
                .frame(height: barHeight)
                .panelGlass(in: PanelMetrics.cardShape)
                .padding(.horizontal, PanelMetrics.cardBleed)
        }
        .frame(width: PanelMetrics.columnWidth)
    }
}

/// The symbol of a panel's small control, with room around it for a click. It takes the accent colour while
/// what it switches is on.
struct PanelToolSymbol: View {
    let systemName: String
    var isOn = false

    var body: some View {
        Image(systemName: systemName)
            .font(.callout)
            .foregroundStyle(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(ThawInk.supporting))
            .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
            .contentShape(Rectangle())
    }
}

/// A panel's small button. Its title is its tooltip and its name for VoiceOver.
struct PanelToolButton: View {
    let systemName: String
    let title: Text
    var place = PanelToolPlace.bar
    var isFocused = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PanelToolSymbol(systemName: systemName)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .modifier(PanelToolChrome(place: place, isFocused: isFocused))
    }
}

/// The view a sidebar menu opens under, handed to set: the frame of the button or row behind it.
struct PanelMenuAnchor: NSViewRepresentable {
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
