//
//  WorkshopStageFeedback.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// The section names under a revealed bar, each under its run, placed by WorkshopRunLabels.
struct WorkshopRunLabelsRow: View {
    static let height: CGFloat = 18

    let bar: WorkshopBar

    var body: some View {
        let runs = bar.sections.compactMap { section in bar.span(of: section).map { (section: section, span: $0) } }
        WorkshopRunLabelsLayout(runs: runs) {
            ForEach(runs, id: \.section) { run in
                WorkshopStageNote(text: Text(run.section.localized), font: ThawType.micro)
            }
        }
        .frame(width: bar.contentWidth, height: Self.height, alignment: .topLeading)
    }
}

/// The washes behind the hidden sections' runs, which tell them from Visible.
struct WorkshopSectionWashes: View {
    let bar: WorkshopBar
    let barHeight: CGFloat

    var body: some View {
        ForEach(bar.sections.filter { $0 != .visible }, id: \.self) { section in
            if let span = bar.span(of: section), span.upperBound > span.lowerBound {
                RoundedRectangle(cornerRadius: ThawRadius.small, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: span.upperBound - span.lowerBound, height: max(0, barHeight - 4))
                    .offset(x: span.lowerBound, y: 2)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The bar's material at its real height, fading out toward the leading edge where an app's menus would be.
struct WorkshopBarMaterial: View {
    @Environment(AppState.self) private var appState
    let height: CGFloat
    let fadeWidth: CGFloat

    var body: some View {
        Color.clear
            .menuBarItemContainer(appState: appState)
            .frame(height: height)
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: fadeWidth)
                    Color.black
                }
            }
            .accessibilityHidden(true)
    }
}

/// Measures each label and puts it where WorkshopRunLabels says.
private struct WorkshopRunLabelsLayout: Layout {
    let runs: [(section: MenuBarSectionName, span: ClosedRange<CGFloat>)]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: proposal.width ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let xs = WorkshopRunLabels.minXs(runs: runs, widths: sizes.map(\.width))
        for (index, subview) in subviews.enumerated() where xs.indices.contains(index) {
            subview.place(at: CGPoint(x: bounds.minX + xs[index], y: bounds.minY), proposal: ProposedViewSize(sizes[index]))
        }
    }
}

/// A capsule of text on the desktop under the bar.
struct WorkshopStageNote: View {
    let text: Text
    var font = ThawType.footnote

    var body: some View {
        text
            .font(font)
            .lineLimit(1)
            .padding(.horizontal, ThawSpacing.compact)
            .padding(.vertical, 1)
            .background(.thinMaterial, in: Capsule())
    }
}
