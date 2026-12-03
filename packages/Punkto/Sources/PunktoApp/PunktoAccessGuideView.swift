//
//  PunktoAccessGuideView.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The guide's content: what to do in System Settings, one numbered step at a time.
struct PunktoAccessGuideView: View {
    let state: PunktoAccessGuide.State
    let close: () -> Void

    private static let width: CGFloat = 320
    private let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
        ?? "Punkto"

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.compact) {
            HStack(spacing: ThawSpacing.base) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(ThawInk.supporting)
                }
                .buttonStyle(.plain)
                .help("Close")
                .accessibilityLabel("Close")
            }
            ForEach(Array(state.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.base) {
                    Text(verbatim: "\(index + 1)")
                        .font(.callout.weight(.semibold).monospacedDigit())
                        .foregroundStyle(ThawInk.supporting)
                    Text(text(for: step))
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if state.steps.contains(.findOrDrag) {
                dragTile
            }
        }
        .padding(ThawSpacing.inset)
        .frame(width: Self.width, alignment: .leading)
    }

    private var title: LocalizedStringKey {
        switch state.pane {
        case .protectionOverride where state.steps.contains(.clickInfo): "Let \(name) control your entire Mac"
        case .protectionOverride: "Add \(name) to System & App Protection Override"
        case .deviceControl, .accessibility: "Turn on \(name)"
        }
    }

    private func text(for step: PunktoAccessGuide.Step) -> LocalizedStringKey {
        switch step {
        case .clickAdd: "Click + below the list."
        case .chooseApp: "Choose \(name)."
        case .overrideProtections: "Choose Override System Protections, not Choose Apps."
        case .allow: "Allow it, and enter your password if macOS asks."
        case .clickInfo: "Click ⓘ next to \(name)."
        case .turnOnEntireMac: "Turn on Control Your Entire Mac and All Apps."
        case .findOrDrag: "Find \(name) in the list, or drag it there from below."
        case .turnOnSwitch: "Turn on its switch."
        }
    }

    /// Before 27.3 the list still takes an app dropped on it.
    private var dragTile: some View {
        HStack(spacing: ThawSpacing.base) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 24, height: 24)
            Text(verbatim: name)
                .font(.callout.weight(.medium))
        }
        .padding(.horizontal, ThawSpacing.base)
        .padding(.vertical, ThawSpacing.tight)
        .background(.quaternary, in: Capsule())
        .draggable(Bundle.main.bundleURL)
        .help("Drag to the list in System Settings")
    }
}
