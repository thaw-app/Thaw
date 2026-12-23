//
//  PictureChoiceCards.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// A choice made by picking a picture, the way System Settings picks an appearance: each picture with its name
/// under it and a ring around the one picked. The cards are one stop for Tab: the arrow keys move between them
/// and Space picks one. VoiceOver gets a radio group named title.
struct PictureChoiceCards<Choice: Hashable, Picture: View>: View {
    private let title: LocalizedStringResource
    @Binding private var selection: Choice
    private let choices: [Choice]
    private let name: (Choice) -> Text
    private let help: (Choice) -> Text?
    private let picture: (Choice) -> Picture

    @FocusState private var isFocused: Bool
    /// The card the arrow keys have moved to, which Space picks.
    @State private var target: Choice?
    /// A click eases the ring over; keys repeat, so a pick from the keyboard moves it at once.
    @State private var isClickPick = false

    init(
        _ title: LocalizedStringResource,
        selection: Binding<Choice>,
        choices: [Choice],
        name: @escaping (Choice) -> Text,
        help: @escaping (Choice) -> Text? = { _ in nil },
        @ViewBuilder picture: @escaping (Choice) -> Picture
    ) {
        self.title = title
        _selection = selection
        self.choices = choices
        self.name = name
        self.help = help
        self.picture = picture
    }

    var body: some View {
        HStack(alignment: .top, spacing: ThawSpacing.gutter) {
            ForEach(choices, id: \.self, content: card)
        }
        .padding(.vertical, PictureCard.focusWidth)
        // The pictures, not the rings around them, line up with the text beside and below.
        .padding(.horizontal, -PictureCard.ringGap)
        .focusable()
        .focused($isFocused)
        // The ring goes around the card the arrow keys are on rather than around all of them.
        .focusEffectDisabled()
        .onChange(of: isFocused) { _, isFocused in
            target = isFocused ? selection : nil
        }
        // Keys move the focus ring at once: they repeat, and motion would trail them.
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
            let step = press.key == .leftArrow || press.key == .upArrow ? -1 : 1
            target = PictureCard.neighbor(of: target ?? selection, step: step, in: choices)
            return .handled
        }
        .onKeyPress(.space) {
            isClickPick = false
            selection = target ?? selection
            return .handled
        }
        .accessibilityRepresentation {
            Picker(selection: $selection) {
                ForEach(choices, id: \.self) { choice in
                    name(choice).tag(choice)
                }
            } label: {
                Text(title)
            }
            .pickerStyle(.radioGroup)
            // In a form the title would be a row label of its own; VoiceOver should read it as the group's name.
            .labelsHidden()
        }
    }

    private func card(_ choice: Choice) -> some View {
        let isSelected = selection == choice
        let hasFocus = isFocused && (target ?? selection) == choice
        let ring = RoundedRectangle(cornerRadius: PictureCard.cornerRadius + PictureCard.ringGap, style: .continuous)
        return VStack(spacing: ThawSpacing.compact) {
            picture(choice)
                .frame(width: PictureCard.size.width, height: PictureCard.size.height)
                .background(.quaternary)
                .clipShape(RoundedRectangle(cornerRadius: PictureCard.cornerRadius, style: .continuous))
                .accessibilityHidden(true)
                .padding(PictureCard.ringGap)
                .overlay {
                    ring.strokeBorder(Color.accentColor, lineWidth: PictureCard.ringWidth)
                        .opacity(isSelected ? 1 : 0)
                }
                .thawSelectionCue(isSelected: isSelected, in: ring)
                .overlay {
                    ring.inset(by: -PictureCard.focusWidth)
                        .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: PictureCard.focusWidth)
                        .opacity(hasFocus ? 1 : 0)
                }
            name(choice)
                .font(ThawType.detail)
                .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(ThawInk.supporting))
        }
        .contentShape(Rectangle())
        .onTapGesture {
            isClickPick = true
            selection = choice
            target = choice
        }
        .help(help(choice) ?? Text(verbatim: ""))
        // Only the ring and the name change, so the same quick fade also suits Reduce Motion.
        .animation(isClickPick ? ThawMotion.quick : nil, value: isSelected)
    }
}

/// The measurements every picture card shares.
enum PictureCard {
    static let size = CGSize(width: 112, height: 64)
    static let cornerRadius: CGFloat = 6
    /// The ring sits this far outside the picture, as the system's appearance choices draw theirs.
    static let ringGap: CGFloat = 3
    static let ringWidth: CGFloat = 2.5
    static let focusWidth: CGFloat = 3

    /// The choice one card along, staying on the first or last card at either end.
    static func neighbor<Choice: Equatable>(of choice: Choice, step: Int, in choices: [Choice]) -> Choice {
        choices.neighbor(of: choice, by: step) ?? choice
    }
}
