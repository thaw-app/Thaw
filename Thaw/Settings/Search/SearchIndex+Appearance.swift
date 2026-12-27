//
//  SearchIndex+Appearance.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

nonisolated extension SearchIndex {
    // MARK: Appearance Settings

    static let appearanceEntries: [SearchEntry] = [
        SearchEntry(
            id: "appearance.roundScreenCorners",
            title: "Round screen corners",
            descriptionText: String(localized: "Draws black over the corners of every display, so they look rounded."),
            pane: .menuBarAppearance,
            section: "Screen corners",
            keywords: String(
                localized: "corners, rounded, radius, screen, display",
                comment: "Words that find the Round screen corners setting in Settings search, separated by commas."
            ).searchTerms,
            property: .appearance("roundScreenCorners")
        ),
        SearchEntry(
            id: "appearance.isDynamic",
            title: "Separate looks for Light and Dark Mode",
            descriptionText: String(localized: "Edit Light and Dark separately. Switch modes below to customize each."),
            pane: .menuBarAppearance,
            keywords: String(
                localized: "dynamic, light, dark, appearance, mode",
                comment: "Words that find the Separate looks for Light and Dark Mode setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "appearance.showsOnlyWhenWindowTouches",
            title: "Only when a window touches the menu bar",
            descriptionText: String(localized: "The menu bar stays clear on a display until a window reaches it."),
            pane: .menuBarAppearance,
            keywords: String(
                localized: "window, maximized, transparent, clear, desktop, automatic",
                comment: "Words that find the Only when a window touches the menu bar setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "appearance.showLookOnBuiltInDisplayOnly",
            title: "Built-in display only",
            descriptionText: String(localized: "Other displays keep the standard menu bar."),
            pane: .menuBarAppearance,
            keywords: String(
                localized: "built-in, display, external, monitor, screen, MacBook, notch",
                comment: "Words that find the Built-in display only setting in Settings search, separated by commas."
            ).searchTerms,
            property: .appearance("showLookOnBuiltInDisplayOnly"),
            needsBuiltInDisplayOffer: true
        ),
        SearchEntry(
            id: "appearance.background",
            title: "Background",
            descriptionText: String(localized: "Fills the menu bar behind or around a custom shape."),
            pane: .menuBarAppearance,
            section: "Background",
            keywords: String(
                localized: "background, style, solid, gradient, glass, adaptive, opacity, shadow, border",
                comment: "Words that find the Background setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "appearance.shape",
            title: "Shape",
            descriptionText: nil,
            pane: .menuBarAppearance,
            section: "Shape",
            keywords: String(
                localized: "shape, full, split, notch, corners, round, square, margin, inset",
                comment: "Words that find the Shape setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "appearance.isInset",
            title: "Inset on notched displays",
            descriptionText: String(localized: "Shrinks the shape slightly so it sits below the notch."),
            pane: .menuBarAppearance,
            section: "Shape",
            keywords: String(
                localized: "inset, notch, shape",
                comment: "Words that find the Inset on notched displays setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "appearance.shapeFill",
            title: "Shape fill",
            descriptionText: String(localized: "Colors the area inside the shape."),
            pane: .menuBarAppearance,
            section: "Shape fill",
            keywords: String(
                localized: "tint, fill, style, solid, gradient, glass, adaptive, opacity, shadow, border",
                comment: "Words that find the Shape fill setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "appearance.beam",
            title: "Beam",
            descriptionText: String(localized: "Light that circles the \(Constants.displayName) Bar and the search field while they're open, and runs along the menu bar's shape while you show hidden items."),
            pane: .menuBarAppearance,
            section: "Shape fill",
            keywords: String(
                localized: "beam, light, glow, border, animation, colorful, mono, ocean, sunset",
                comment: "Words that find the Beam setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "appearance.reset",
            title: "Reset Appearance",
            descriptionText: String(localized: "Restore the default menu bar appearance."),
            pane: .menuBarAppearance,
            keywords: String(
                localized: "reset, appearance, default",
                comment: "Words that find the Reset Appearance setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
    ]
}
