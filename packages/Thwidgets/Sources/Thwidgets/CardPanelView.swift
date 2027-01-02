//
//  CardPanelView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

/// What a card's panel shows: the card itself and, when the pointer opened it, what its menu says and does.
struct CardPanelView: View {
    static let width: CGFloat = 260

    let model: CardModel
    var report: [CardSection] = []
    /// Nil for a card that only shows itself for a moment.
    var actions: (any CardActions)?

    @State private var sections: [CardMenuSection]?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardView(model: model)
            ForEach(report.filter { !$0.lines.isEmpty }, id: \.title) { section in
                PanelSection(title: section.title) {
                    ForEach(Array(section.lines.enumerated()), id: \.offset) { Text($0.element) }
                }
            }
            if let sections {
                ForEach(Array(sections.filter { !$0.items.isEmpty }.enumerated()), id: \.offset) { _, section in
                    PanelSection(title: section.title) {
                        ForEach(Array(section.items.enumerated()), id: \.offset) { row($0.element) }
                    }
                }
            } else if actions != nil, let placeholder = model.card.actionPlaceholder {
                PanelSection(title: nil) { Text(placeholder).foregroundStyle(.secondary) }
            }
        }
        .padding(8)
        .frame(width: Self.width)
        .task { await find() }
    }

    /// What takes a second step in the menu, such as quitting an app, isn't offered here. Of several choices it is the first.
    @ViewBuilder
    private func row(_ item: CardMenuItem) -> some View {
        if let action = item.choices.first?.action ?? item.action, item.actionTitle == nil {
            Button { perform(action) } label: {
                HStack {
                    Text(item.title)
                    Spacer(minLength: 0)
                    if item.isOn {
                        Image(systemName: "checkmark")
                    }
                }
            }
            .buttonStyle(PanelRowStyle())
            .help(item.choices.first?.title ?? "")
            .accessibilityHint(item.choices.first?.title ?? "")
            .accessibilityAddTraits(item.isOn ? .isSelected : [])
        } else {
            Text(item.title)
        }
    }

    private func perform(_ action: CardAction) {
        guard let actions else { return }
        Task {
            if await !actions.perform(action) {
                NSSound.beep()
            }
            await find()
        }
    }

    private func find() async {
        guard let actions else { return }
        let found = await actions.sections(for: model.card)
        guard !Task.isCancelled else { return }
        sections = found
        guard let placeholder = model.card.measuringPlaceholder else { return }
        sections = found + [CardMenuSection(items: [CardMenuItem(line: placeholder)])]
        let measured = await actions.measured(for: model.card)
        if !Task.isCancelled {
            sections = found + measured
        }
    }
}

/// The system's styles draw as if switched off in a window that isn't the key one.
private struct PanelRowStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.vertical, 2)
            .contentShape(.rect)
            .background(.primary.opacity(configuration.isPressed ? 0.2 : isHovered ? 0.1 : 0), in: .rect(cornerRadius: 5).inset(by: -4))
            .onHover { isHovered = $0 }
    }
}

private struct PanelSection<Content: View>: View {
    let title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let title {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            content
                .font(.callout)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
    }
}
