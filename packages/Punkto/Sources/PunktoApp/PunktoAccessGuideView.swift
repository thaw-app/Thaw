//
//  PunktoAccessGuideView.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The guide's content: what to do in System Settings, one numbered step at a time, then a
/// confirmation once Punkto has access.
struct PunktoAccessGuideView: View {
    let state: PunktoAccessGuide.State
    let close: () -> Void

    private static let width: CGFloat = 320

    var body: some View {
        Group {
            if state.isDone {
                done
            } else {
                steps
            }
        }
        .padding(ThawSpacing.inset)
        .frame(width: Self.width, alignment: .leading)
    }

    private var done: some View {
        HStack(spacing: ThawSpacing.base) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.green)
                .accessibilityHidden(true)
            Text(PunktoAccessGuide.doneText)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.compact) {
            HStack(spacing: ThawSpacing.base) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                Text(PunktoAccessGuide.title(for: state.pane, steps: state.steps))
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(ThawInk.supporting)
                }
                .buttonStyle(.plain)
                .help(Text("Close", bundle: .module))
                .accessibilityLabel(Text("Close", bundle: .module))
            }
            ForEach(Array(state.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.base) {
                    Text(verbatim: "\(index + 1)")
                        .font(.callout.weight(.semibold).monospacedDigit())
                        .foregroundStyle(ThawInk.supporting)
                    Text(PunktoAccessGuide.text(for: step))
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if state.steps.contains(.findOrDrag) {
                dragTile
            }
        }
    }

    /// Before 27.3 the list still takes an app dropped on it.
    private var dragTile: some View {
        HStack(spacing: ThawSpacing.base) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 24, height: 24)
            Text(verbatim: PunktoAccessGuide.appName)
                .font(.callout.weight(.medium))
        }
        .padding(.horizontal, ThawSpacing.base)
        .padding(.vertical, ThawSpacing.tight)
        .background(.quaternary, in: Capsule())
        .draggable(Bundle.main.bundleURL)
        .help(Text("Drag to the list in System Settings", bundle: .module))
    }
}

#if DEBUG
    extension PunktoAccessGuide.State {
        /// A guide on one System Settings pane, for previews.
        static func preview(
            _ pane: PunktoAccessibility.Pane,
            limited: Bool = false,
            isDone: Bool = false
        ) -> PunktoAccessGuide.State {
            let state = PunktoAccessGuide.State()
            state.pane = pane
            state.steps = PunktoAccessGuide.steps(for: pane, limited: limited)
            state.isDone = isDone
            return state
        }
    }

    #Preview("Accessibility") {
        PunktoAccessGuideView(state: .preview(.accessibility), close: {})
    }

    #Preview("Protection Override") {
        PunktoAccessGuideView(state: .preview(.protectionOverride), close: {})
    }

    #Preview("Protection Override, limited") {
        PunktoAccessGuideView(state: .preview(.protectionOverride, limited: true), close: {})
    }

    #Preview("Done") {
        PunktoAccessGuideView(state: .preview(.accessibility, isDone: true), close: {})
    }
#endif
