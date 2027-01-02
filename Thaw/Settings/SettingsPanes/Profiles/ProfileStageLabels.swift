//
//  ProfileStageLabels.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// The section names under the bar, each under its run, placed by ProfileSectionLabels.
struct ProfileSectionLabelsRow: View {
    static let height: CGFloat = 18

    let bar: ProfileStageBar

    var body: some View {
        let runs = bar.sections.compactMap { section in bar.span(of: section).map { (section: section, span: $0) } }
        ProfileSectionLabelsLayout(runs: runs) {
            ForEach(runs, id: \.section) { run in
                ProfileStageNote(text: Text(run.section.localized), font: ThawType.micro)
            }
        }
        .frame(width: bar.contentWidth, height: Self.height, alignment: .topLeading)
    }
}

/// The washes behind the hidden sections' runs, which tell them from Visible.
struct ProfileSectionWashes: View {
    let bar: ProfileStageBar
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
struct ProfileStageBarMaterial: View {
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

/// Measures each label and puts it where ProfileSectionLabels says.
private struct ProfileSectionLabelsLayout: Layout {
    let runs: [(section: MenuBarSectionName, span: ClosedRange<CGFloat>)]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: proposal.width ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let xs = ProfileSectionLabels.minXs(runs: runs, widths: sizes.map(\.width))
        for (index, subview) in subviews.enumerated() where xs.indices.contains(index) {
            subview.place(at: CGPoint(x: bounds.minX + xs[index], y: bounds.minY), proposal: ProposedViewSize(sizes[index]))
        }
    }
}

/// A capsule of text on the desktop under the bar.
struct ProfileStageNote: View {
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

/// Where the section names under the bar sit, each under its run: Visible's starts at its run's leading edge and the
/// others end at their run's trailing edge, so the two names at a boundary read as its two sides.
nonisolated enum ProfileSectionLabels {
    /// From the boundary to a label's near end.
    static let inset: CGFloat = 6
    /// Between two labels that a narrow run pushes together.
    static let gap: CGFloat = 4

    /// Each label's leading x, in bar order. A label that would run into the one after it moves left.
    static func minXs(runs: [(section: MenuBarSectionName, span: ClosedRange<CGFloat>)], widths: [CGFloat]) -> [CGFloat] {
        var xs = [CGFloat](repeating: 0, count: runs.count)
        var limit = CGFloat.infinity
        for index in runs.indices.reversed() {
            let run = runs[index]
            let x = run.section == .visible
                ? run.span.lowerBound + inset
                : min(run.span.upperBound - inset, limit - gap) - widths[index]
            xs[index] = x
            limit = x
        }
        return xs
    }
}
