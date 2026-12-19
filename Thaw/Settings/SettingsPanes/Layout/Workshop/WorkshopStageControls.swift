//
//  WorkshopStageControls.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// A grip on a boundary between sections. Dragged, it moves the boundary along the bar; VoiceOver moves it one app
/// at a time.
struct WorkshopHandleView: View {
    /// Wide enough to grab without aiming; a click on its edge still goes to the app under it.
    static let hitWidth: CGFloat = 24

    let model: WorkshopModel
    let boundary: WorkshopBar.Boundary
    @State private var isHovered = false

    private var isDragged: Bool {
        model.handle?.right == boundary.right
    }

    /// Under the pointer while dragged; the veil's edge snaps from app to app behind it.
    private var x: CGFloat {
        guard let handle = model.handle, isDragged else { return boundary.x }
        return handle.x
    }

    var body: some View {
        let grows = isHovered || isDragged
        ZStack {
            Capsule()
                .fill(Color.accentColor)
                .frame(width: grows ? 3 : 2, height: max(0, model.barHeight - 6))
            Capsule()
                .fill(Color.accentColor)
                .overlay { Capsule().strokeBorder(.white.opacity(0.9), lineWidth: 1) }
                .frame(width: grows ? 9 : 7, height: grows ? 18 : 14)
        }
        .frame(width: Self.hitWidth, height: model.barHeight)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .thawAnimation(ThawMotion.quick, value: grows)
        .pointerStyle(.columnResize)
        .help(Text(help))
        .onTapGesture(coordinateSpace: .named(WorkshopSpace.name)) { point in
            model.clickBar(at: point.x - model.barMinX, modifierFlags: NSEvent.modifierFlags)
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named(WorkshopSpace.name))
                .onChanged { model.dragHandle(boundary, by: $0.translation.width, at: $0.location) }
                .onEnded { _ in model.releaseHandle() }
        )
        .offset(x: x - Self.hitWidth / 2)
        .accessibilityRepresentation {
            // A slider over how many apps the leading side holds, so VoiceOver offers to adjust it.
            let counts = counts
            let leading = Double(counts[0].count)
            Slider(
                value: Binding(get: { leading }, set: { new in
                    if new != leading {
                        model.nudge(boundary, by: new > leading ? 1 : -1)
                    }
                }),
                in: 0 ... Double(max(1, counts[0].count + counts[1].count)),
                step: 1
            ) {
                Text(label)
            }
            .accessibilityValue(Text(verbatim: ListFormatter.localizedString(byJoining: counts.map {
                String(localized: WorkshopStripView.title(of: $0))
            })))
        }
    }

    private var label: LocalizedStringResource {
        boundary.left == .alwaysHidden ? "Edge between Always Hidden and Hidden" : "Edge between Hidden and Visible"
    }

    private var help: LocalizedStringResource {
        boundary.left == .alwaysHidden
            ? "Drag to move apps between Always Hidden and Hidden"
            : "Drag to move apps between Hidden and Visible"
    }

    /// How many apps each side holds, leading side first, which each adjustment changes by one.
    private var counts: [WorkshopStrip.Count] {
        let entries = model.bar.entries.filter { $0.width > 0 }
        return [boundary.left, boundary.right].map { section in
            WorkshopStrip.Count(section: section, count: entries.count { $0.section == section })
        }
    }
}
