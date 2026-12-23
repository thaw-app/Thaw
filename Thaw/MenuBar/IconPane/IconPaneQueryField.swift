//
//  IconPaneQueryField.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// What's been typed to filter the apps, with a way to clear it. The typing goes to the pane, which keeps the arrow
/// keys, so the field only shows it. As the sidebar's search field it is there before anything is typed too, and
/// says what to type.
struct IconPaneQueryField: View {
    /// The sidebar's search field: whether the keyboard is on it, whether the pane takes the keys, which shows an
    /// insertion point, and what a click on it does.
    struct Search {
        let isFocused: Bool
        let showsCaret: Bool
        let focus: () -> Void
    }

    let query: String
    /// Nil for the filter under the icon.
    var search: Search?
    let clear: () -> Void

    var body: some View {
        if let search {
            // Its card is the field, so it draws no well of its own.
            HStack(spacing: ThawSpacing.base) {
                PanelIcon(systemName: "magnifyingglass", isActive: false)
                    .accessibilityHidden(true)
                text
                    .accessibilityLabel(Text("Search Items"))
                    .accessibilityValue(Text(verbatim: query))
                Spacer(minLength: 0)
                // Laid out while nothing is typed, so the field keeps its height as typing starts.
                if query.isEmpty {
                    clearButton.hidden().accessibilityHidden(true)
                } else {
                    clearButton
                }
            }
            .panelRowPadding()
            .background(RowHighlight(isFocused: search.isFocused))
            .contentShape(Rectangle())
            .onTapGesture(perform: search.focus)
        } else {
            HStack(spacing: ThawSpacing.compact) {
                Image(systemName: "line.3.horizontal.decrease")
                    .foregroundStyle(ThawInk.supporting)
                    .accessibilityHidden(true)
                text
                    .accessibilityLabel(Text("Filter items"))
                    .accessibilityValue(Text(verbatim: query))
                Spacer(minLength: 0)
                clearButton
            }
            .font(.callout)
            .padding(.horizontal, ThawSpacing.row)
            .padding(.vertical, ThawSpacing.compact)
            .background(.quaternary, in: Capsule())
            .panelRowPadding()
        }
    }

    @ViewBuilder
    private var text: some View {
        if query.isEmpty {
            Text("Search Items…")
                .foregroundStyle(ThawInk.supporting)
                .overlay(alignment: .leading) { caret.offset(x: -IconPaneCaret.width / 2) }
        } else {
            Text(verbatim: query)
                .lineLimit(1)
                .truncationMode(.head)
                .overlay(alignment: .trailing) { caret.offset(x: IconPaneCaret.width / 2) }
        }
    }

    /// Lit again by each change to the query, as a text field's is by typing.
    @ViewBuilder
    private var caret: some View {
        if search?.showsCaret == true {
            IconPaneCaret().id(query)
        }
    }

    private var clearButton: some View {
        let title = search == nil ? Text("Clear filter") : Text("Clear Search")
        return Button(action: clear) {
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(ThawInk.supporting)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Outlines the sidebar's search card, which is its field, in red while Return has found nothing to open, as Search
/// outlines its field.
struct IconPaneSearchRefusal: ViewModifier {
    @ObservedObject var refusal: ReturnRefusal

    func body(content: Content) -> some View {
        content.overlay {
            if refusal.isShown {
                PanelMetrics.cardShape.strokeBorder(Color(nsColor: .systemRed), lineWidth: 1.5)
            }
        }
    }
}

/// The insertion point where typing goes, blinking as a text field's does and steady under Reduce Motion.
private struct IconPaneCaret: View {
    static let width: CGFloat = 2
    private static let blink = Duration.milliseconds(500)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLit = true

    var body: some View {
        Capsule()
            .fill(Color(nsColor: .textInsertionPointColor))
            .frame(width: Self.width)
            .opacity(isLit || reduceMotion ? 1 : 0)
            .task(id: reduceMotion) {
                isLit = true
                guard !reduceMotion else { return }
                while (try? await Task.sleep(for: Self.blink)) != nil {
                    isLit.toggle()
                }
            }
            .accessibilityHidden(true)
    }
}
