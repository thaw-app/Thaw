//
//  IconPaneWindow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawBar

/// The pane's window, which grows out of the icon as the Thaw Bar and search grow out of theirs, or slides in
/// from the screen's edge as a sidebar.
final class IconPaneWindow: MenuBarPanelWindow, MorphingPanel {
    lazy var morph = PanelMorphAnimator(window: self)
}
