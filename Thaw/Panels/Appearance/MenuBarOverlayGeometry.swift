//
//  MenuBarOverlayGeometry.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension MenuBarOverlayPanel {
    /// The bar height the panel is sized to. In a fullscreen Space the panel was seen 22 pt taller
    /// than the bar (#1229), so the app menu's own height, which is the bar as drawn, caps it there.
    static nonisolated func overlayBarHeight(
        windowHeight: CGFloat,
        applicationMenuHeight: CGFloat?,
        isFullscreenSpace: Bool,
        readsOwnMenuFrame: Bool
    ) -> CGFloat {
        // Another screen borrows the main screen's menu frame, whose height may not be its own.
        guard isFullscreenSpace, readsOwnMenuFrame, let applicationMenuHeight, applicationMenuHeight > 0 else {
            return windowHeight
        }
        return min(windowHeight, applicationMenuHeight)
    }
}

/// Plain glass shades a sheet's short ends differently from its long edges, in a triangle half the sheet's height deep.
/// The sheet overhangs the bar on both sides, so every end of a shape is cut from its middle.
nonisolated enum MenuBarGlassSheet {
    static let overhang: CGFloat = 64

    /// A path in the bar's coordinates, moved into the overhanging sheet's.
    static func mask(_ path: CGPath) -> CGPath {
        var shift = CGAffineTransform(translationX: overhang, y: 0)
        return path.copy(using: &shift) ?? path
    }
}

nonisolated enum MenuBarLiquidGlassGeometry {
    /// The corner radius for the glass under one component of a path.
    ///
    /// A menu bar shape is a capsule, so half its shorter side fits. A Thaw Bar with square corners,
    /// several rows, or the extra height it gets on a notched display is not one. A capsule of glass
    /// under it stops short of the corners, and the tint and border drawn to the real path show there
    /// with no glass behind them. Pass the path's own radius for such a shape.
    static func glassCornerRadius(for bounds: CGRect, pathCornerRadius: CGFloat? = nil) -> CGFloat {
        let capsule = min(bounds.width, bounds.height) / 2
        guard let pathCornerRadius else { return capsule }
        return pathCornerRadius.clamped(min: 0, max: capsule)
    }

    static func componentBounds(of path: CGPath) -> [CGRect] {
        var bounds = [CGRect]()
        var component = CGMutablePath()

        func finishComponent() {
            guard !component.isEmpty else { return }
            let componentBounds = component.boundingBoxOfPath
            if !componentBounds.isEmpty {
                bounds.append(componentBounds)
            }
            component = CGMutablePath()
        }

        path.applyWithBlock { pointer in
            let element = pointer.pointee
            switch element.type {
            case .moveToPoint:
                finishComponent()
                component.move(to: element.points[0])
            case .addLineToPoint:
                component.addLine(to: element.points[0])
            case .addQuadCurveToPoint:
                component.addQuadCurve(
                    to: element.points[1],
                    control: element.points[0]
                )
            case .addCurveToPoint:
                component.addCurve(
                    to: element.points[2],
                    control1: element.points[0],
                    control2: element.points[1]
                )
            case .closeSubpath:
                component.closeSubpath()
                finishComponent()
            @unknown default:
                break
            }
        }
        finishComponent()
        return bounds
    }
}

nonisolated enum MenuBarSplitPillGeometry {
    /// The notch a pill must stay clear of, and by how much; a nil frame means the display has none.
    struct Notch {
        static let none = Notch(frame: nil, margin: 0)

        var frame: CGRect?
        var margin: CGFloat
    }

    /// On a notched display, the same status run can have a group on each side.
    struct ItemSpans: Equatable {
        private(set) var overflow: ClosedRange<CGFloat>?
        private(set) var trailing: ClosedRange<CGFloat>?

        init(_ frames: [CGRect], notch: CGRect?, on screen: CGRect? = nil) {
            for frame in frames {
                if let screen, frame.midX < screen.minX || frame.midX > screen.maxX { continue }
                if let notch, frame.minX >= notch.minX, frame.maxX <= notch.maxX { continue }
                if Self.isOverflow(frame, notch: notch) {
                    overflow = Self.extending(overflow, to: frame)
                } else {
                    trailing = Self.extending(trailing, to: frame)
                }
            }
        }

        static func isOverflow(_ frame: CGRect, notch: CGRect?) -> Bool {
            notch.map { frame.midX < $0.midX } ?? false
        }

        private static func extending(_ span: ClosedRange<CGFloat>?, to frame: CGRect) -> ClosedRange<CGFloat> {
            min(span?.lowerBound ?? frame.minX, frame.minX) ... max(span?.upperBound ?? frame.maxX, frame.maxX)
        }
    }

    struct StatusBounds {
        var trailing: CGRect = .zero
        var overflow: CGRect = .zero

        var isEmpty: Bool { trailing == .zero && overflow == .zero }
    }

    struct PillBounds {
        var leading: CGRect = .zero
        var status = StatusBounds()
        var workspaceBars: [CGRect] = []
    }

    /// Cached geometry and display context evaluated when following a live visible-edge sample.
    struct VisibleEdgeState {
        let itemBounds: [CGRect]
        let stableTrailingBounds: CGRect
        let screenFrame: CGRect
        let revealedSection: MenuBarSection.Name?
        var isTransitioning = false
        var sourceScreenFrame: CGRect?
        var notch: CGRect?
    }

    static func followingVisibleEdge(
        _ sample: MenuBarLeadingEdgeSample,
        state: VisibleEdgeState
    ) -> (itemBounds: [CGRect], stableTrailingBounds: CGRect, needsSeparateRead: Bool) {
        // Only the display that supplied these bounds may correct a mirrored pill's edge.
        guard sample.screenFrame == state.screenFrame || sample.screenFrame == state.sourceScreenFrame,
              state.revealedSection == nil, !state.isTransitioning
        else {
            return (state.itemBounds, state.stableTrailingBounds, false)
        }
        let edge = state.screenFrame.maxX - (sample.screenFrame.maxX - sample.x)
        guard let currentMinX = state.itemBounds.lazy.map(\.minX).min(),
              abs(currentMinX - edge) >= 1,
              let reference = state.itemBounds.first
        else { return (state.itemBounds, state.stableTrailingBounds, false) }
        // A single edge on the far side of the notch cannot describe both groups.
        if let notch = state.notch, min(currentMinX, edge) < notch.maxX {
            return (state.itemBounds, state.stableTrailingBounds, true)
        }
        var updated = state.itemBounds
        if edge > currentMinX {
            updated = state.itemBounds.compactMap { bounds in
                guard bounds.maxX > edge else { return nil }
                guard bounds.minX < edge else { return bounds }
                return CGRect(x: edge, y: bounds.minY, width: bounds.maxX - edge, height: bounds.height)
            }
        } else {
            updated.append(CGRect(x: edge, y: reference.minY, width: currentMinX - edge, height: reference.height))
        }
        var stable = state.stableTrailingBounds
        if !stable.isEmpty {
            let minX = stable.minX + (edge - currentMinX)
            if minX < stable.maxX {
                stable = CGRect(x: minX, y: stable.minY, width: stable.maxX - minX, height: stable.height)
            }
        }
        return (updated, stable, false)
    }

    static func leadingBounds(
        applicationMenuFrame: CGRect,
        trailingContentMinX: CGFloat?,
        in rect: CGRect,
        screenFrame: CGRect,
        trailingPadding: CGFloat,
        leadingMargin: CGFloat,
        notch: Notch
    ) -> CGRect {
        let screenOriginX = screenFrame.minX
        let leftX = rect.minX + leadingMargin
        var rightX = if applicationMenuFrame.width > 0 {
            applicationMenuFrame.maxX - screenOriginX + trailingPadding
        } else {
            rect.maxX
        }

        if let notchFrame = notch.frame {
            rightX = min(rightX, notchFrame.minX - screenOriginX - notch.margin)
        }
        if let trailingContentMinX {
            rightX = min(rightX, trailingContentMinX - screenOriginX - 4)
        }

        rightX = min(max(rightX, rect.minX), rect.maxX)
        return CGRect(
            x: leftX,
            y: rect.minY,
            width: max(0, rightX - leftX),
            height: rect.height
        )
    }

    /// The display's trailing end stays anchored. Overflow wraps only the items left of the notch.
    static func statusBounds(
        itemBounds: [CGRect],
        in rect: CGRect,
        screenFrame: CGRect,
        leadingOutset: CGFloat,
        trailingMargin: CGFloat,
        notch: Notch
    ) -> StatusBounds {
        let spans = ItemSpans(itemBounds, notch: notch.frame, on: screenFrame)
        func bounds(from start: CGFloat, to end: CGFloat) -> CGRect {
            let left = max(rect.minX, start - screenFrame.minX)
            let right = min(rect.maxX, end - screenFrame.minX)
            guard right > left else { return .zero }
            return CGRect(x: left, y: rect.minY, width: right - left, height: rect.height)
        }
        // The gap may take some padding, but must not cut into the end items.
        let minimumOutset = leadingOutset / 2
        var result = StatusBounds()
        if let trailing = spans.trailing {
            let leftLimit = notch.frame.map { frame in
                max(frame.maxX, min(frame.maxX + notch.margin, trailing.lowerBound - minimumOutset))
            } ?? screenFrame.minX
            result.trailing = bounds(
                from: max(trailing.lowerBound - leadingOutset, leftLimit),
                to: max(screenFrame.minX + rect.maxX - trailingMargin, trailing.upperBound)
            )
        }
        if let overflow = spans.overflow, let frame = notch.frame {
            let rightLimit = max(frame.minX - notch.margin, overflow.upperBound + minimumOutset)
            result.overflow = bounds(
                from: overflow.lowerBound - leadingOutset,
                to: min(overflow.upperBound + leadingOutset, frame.minX, rightLimit)
            )
        }
        return result
    }

    /// Section/reveal state used when deciding which AX frames belong in the
    /// split trailing pill.
    nonisolated struct TrailingPillContext {
        var revealedSection: MenuBarSection.Name?
        var section: (MenuBarItem) -> MenuBarSection.Name
        /// Whether the bar draws an item whatever its section says.
        var isDrawn: (MenuBarItem) -> Bool = { _ in false }
        /// The CG frames of the displays whose bars an item may sit on.
        var displayBounds: [CGRect] = BarAxis.liveDisplayBounds()
    }

    /// While geometry is frozen for reflow, only the application menu may change.
    /// Once settled, a fresh menu with no status items clears the old trailing pill.
    static func resolveSplitPathBounds(
        _ current: PillBounds,
        stable: PillBounds,
        geometryFrozen: Bool
    ) -> (draw: PillBounds, nextStable: PillBounds) {
        if geometryFrozen, stable.leading != .zero || !stable.status.isEmpty {
            var frozen = stable
            if current.leading != .zero { frozen.leading = current.leading }
            return (frozen, frozen)
        }
        if current.leading != .zero {
            return (current, current)
        }
        if current.status.isEmpty, stable.leading != .zero,
           stable.status.trailing.isEmpty || !stable.leading.intersects(stable.status.trailing)
        {
            return (stable, stable)
        }
        return (current, stable)
    }

    /// Only real items constrain the margin. `statusBounds` anchors the pill to the
    /// display even when macOS omits the system modules from the read.
    static func trailingPillBounds(
        from items: [MenuBarItem],
        context: TrailingPillContext,
        mapBounds: (CGRect) -> CGRect = { $0 }
    ) -> [CGRect] {
        let isRevealingHidden = context.revealedSection == .hidden
            || context.revealedSection == .alwaysHidden
        let isRevealingAlwaysHidden = context.revealedSection == .alwaysHidden

        return items.compactMap { item -> CGRect? in
            guard shouldIncludeItemInTrailingPill(
                item,
                among: items,
                context: context,
                isRevealingHidden: isRevealingHidden,
                isRevealingAlwaysHidden: isRevealingAlwaysHidden
            ) else {
                return nil
            }
            return mapBounds(item.bounds)
        }
    }

    /// Whether a live status item should contribute to the split trailing pill.
    static func shouldIncludeItemInTrailingPill(
        _ item: MenuBarItem,
        among peers: [MenuBarItem],
        context: TrailingPillContext,
        isRevealingHidden: Bool,
        isRevealingAlwaysHidden: Bool
    ) -> Bool {
        let isHiddenSectionDivider = item.isControlItem
            && !item.tag.matchesVisibleControlItem
        guard !item.isSystemClone,
              !isHiddenSectionDivider,
              item.isOnScreen,
              !item.isFoldedBehindNativeOverflow,
              !item.bounds.isEmpty,
              !item.isParkedOffMenuBarBand(among: peers, screens: context.displayBounds)
        else {
            return false
        }

        if isRevealingHidden {
            if item.tag.matchesVisibleControlItem {
                return true
            }
            if context.section(item) == .alwaysHidden, !isRevealingAlwaysHidden {
                return false
            }
            return true
        }

        // Exclude CC-hidden Sound/WiFi far-left AX slots so the pill does not span empty space.
        // Non-concealable Spotlight/Clock items are forcedVisible and resolve to visible.
        // A hidden icon macOS still draws, as with an app split across sections, stays in.
        return context.section(item) == .visible || context.isDrawn(item)
    }
}
