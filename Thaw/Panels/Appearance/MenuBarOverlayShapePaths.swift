//
//  MenuBarOverlayShapePaths.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa

/// Pure construction of the overlay's shape paths.
///
/// Kept apart from the content view so the drawing geometry can be reasoned
/// about without a live panel: every value a path depends on is a parameter,
/// and nothing here touches the view's state.
enum MenuBarShapePathBuilder {
    /// The configured margins, in points, at the bar's ends and either side of the notch.
    struct Margins {
        var left: Double
        var right: Double
        var notch: Double
    }

    /// Pulls rect in so that an inset shape clears the edges of a notched
    /// menu bar.
    ///
    /// The top and bottom always come in by amount. Horizontally only the
    /// rounded ends move: a square end is already flush with the edge it sits
    /// against and has no curve needing room.
    ///
    /// Returns rect untouched on displays without a notch, or when the
    /// configuration does not ask for an inset shape.
    static func insetForNotch(
        _ rect: CGRect,
        outerCaps: MenuBarFullShapeInfo,
        isInset: Bool,
        screen: NSScreen,
        amount: CGFloat
    ) -> CGRect {
        guard isInset, screen.hasNotch else {
            return rect
        }
        var rect = rect.insetBy(dx: 0, dy: amount)
        if outerCaps.leadingEndCap == .round {
            rect.origin.x += amount
            rect.size.width -= amount
        }
        if outerCaps.trailingEndCap == .round {
            rect.size.width -= amount
        }
        return rect
    }

    /// A path filling rect, finished at each end by the given cap.
    ///
    /// A round end curves by the caps' roundness, up to a semicircle of the
    /// bar's own height; a square end is squared off.
    ///
    /// On displays without a notch the shape is pulled a hair inside rect:
    /// one point off the top and bottom, and one point off each rounded end so
    /// its curve is not clipped by the edge of the screen.
    static func shapePath(
        in rect: CGRect,
        caps: MenuBarFullShapeInfo,
        screen: NSScreen
    ) -> NSBezierPath {
        let insetRect: CGRect =
            if screen.hasNotch {
                rect
            } else {
                CGRect(
                    x: rect.origin.x + (caps.leadingEndCap == .round ? 1 : 0),
                    y: rect.origin.y + 1,
                    width: rect.width
                        - (caps.leadingEndCap == .round ? 1 : 0)
                        - (caps.trailingEndCap == .round ? 1 : 0),
                    height: rect.height - 2
                )
            }

        let radius = cornerRadius(of: insetRect, roundness: caps.roundness)
        var path = NSBezierPath(roundedRect: insetRect, xRadius: radius, yRadius: radius)
        // A square end covers the rounded corners on its half.
        let halfWidth = insetRect.width / 2
        if caps.leadingEndCap == .square {
            path = path.union(NSBezierPath(rect: CGRect(x: insetRect.minX, y: insetRect.minY, width: halfWidth, height: insetRect.height)))
        }
        if caps.trailingEndCap == .square {
            path = path.union(NSBezierPath(rect: CGRect(x: insetRect.midX, y: insetRect.minY, width: halfWidth, height: insetRect.height)))
        }
        return path
    }

    /// The corner radius for a roundness from 0 to 1; 1 is a half-circle the
    /// height of rect, or of its width when it is narrower than it is tall.
    static func cornerRadius(of rect: CGRect, roundness: Double) -> CGFloat {
        guard rect.width > 0, rect.height > 0 else { return 0 }
        return min(rect.width, rect.height) / 2 * CGFloat(roundness.clamped(to: 0 ... 1))
    }

    /// One path holding both pills of a two-part shape.
    static func pillPairPath(
        leading: CGRect,
        trailing: CGRect,
        leadingCaps: MenuBarFullShapeInfo,
        trailingCaps: MenuBarFullShapeInfo,
        screen: NSScreen
    ) -> NSBezierPath {
        let path = NSBezierPath()
        path.append(shapePath(in: leading, caps: leadingCaps, screen: screen))
        path.append(shapePath(in: trailing, caps: trailingCaps, screen: screen))
        return path
    }

    /// Returns a path for the MenuBarShapeKind.full shape kind.
    ///
    /// insetAmount is nil when the appearance manager is unavailable, and
    /// the caller then has nothing to draw, so it gets an empty path.
    static func fullShapePath(
        in rect: CGRect,
        info: MenuBarFullShapeInfo,
        isInset: Bool,
        screen: NSScreen,
        leftMargin: Double,
        rightMargin: Double,
        insetAmount: CGFloat?
    ) -> NSBezierPath {
        guard let insetAmount else {
            return NSBezierPath()
        }
        var rect = rect
        rect.origin.x += leftMargin
        rect.size.width -= (leftMargin + rightMargin)
        rect = insetForNotch(
            rect,
            outerCaps: info,
            isInset: isInset,
            screen: screen,
            amount: insetAmount
        )
        return shapePath(in: rect, caps: info, screen: screen)
    }

    /// Returns a path for the MenuBarShapeKind.notch shape kind.
    /// Behaves like full on non-notched displays, splits at the notch
    /// on notched displays.
    ///
    /// insetAmount is nil when the appearance manager is unavailable, and
    /// the caller then has nothing to draw, so it gets an empty path.
    static func notchShapePath(
        in rect: CGRect,
        info: MenuBarNotchShapeInfo,
        isInset: Bool,
        screen: NSScreen,
        margins: Margins,
        insetAmount: CGFloat?
    ) -> NSBezierPath {
        guard let insetAmount else {
            return NSBezierPath()
        }

        // Non-notched: behaves like full shape using the outer end caps
        guard screen.hasNotch,
              let topLeft = screen.auxiliaryTopLeftArea,
              let topRight = screen.auxiliaryTopRightArea
        else {
            return fullShapePath(
                in: rect,
                info: info.outerEndCaps,
                isInset: isInset,
                screen: screen,
                leftMargin: margins.left,
                rightMargin: margins.right,
                insetAmount: insetAmount
            )
        }

        let rect = insetForNotch(
            rect,
            outerCaps: info.outerEndCaps,
            isInset: isInset,
            screen: screen,
            amount: insetAmount
        )

        return notchSplitPath(
            in: rect,
            info: info,
            isInset: isInset,
            screen: screen,
            margins: margins,
            insetAmount: insetAmount,
            areas: NotchAuxiliaryAreas(topLeft: topLeft, topRight: topRight)
        )
    }

    private struct NotchAuxiliaryAreas {
        let topLeft: CGRect
        let topRight: CGRect
    }

    private static func notchSplitPath(
        in rect: CGRect,
        info: MenuBarNotchShapeInfo,
        isInset: Bool,
        screen: NSScreen,
        margins: Margins,
        insetAmount: CGFloat,
        areas: NotchAuxiliaryAreas
    ) -> NSBezierPath {
        let screenOrigin = screen.frame.minX

        let leadingBounds: CGRect = {
            let notchLeftX = areas.topLeft.maxX - screenOrigin - margins.notch
            let adjustedMinX = rect.minX + margins.left
            let width = max(0, notchLeftX - adjustedMinX)
            return CGRect(x: adjustedMinX, y: rect.minY, width: width, height: rect.height)
        }()

        let trailingBounds: CGRect = {
            let notchRightX = areas.topRight.minX - screenOrigin + margins.notch
            let maxX = rect.maxX - margins.right
            let width = max(0, maxX - notchRightX)
            return CGRect(x: notchRightX, y: rect.minY, width: width, height: rect.height)
        }()

        if leadingBounds.width <= 0 || trailingBounds.width <= 0
            || leadingBounds.intersects(trailingBounds)
        {
            return fullShapePath(
                in: rect,
                info: info.outerEndCaps,
                isInset: isInset,
                screen: screen,
                leftMargin: margins.left,
                rightMargin: margins.right,
                insetAmount: insetAmount
            )
        }

        return pillPairPath(
            leading: leadingBounds,
            trailing: trailingBounds,
            leadingCaps: info.leading,
            trailingCaps: info.trailing,
            screen: screen
        )
    }

    /// Builds the split shape from the application menu, the status groups and any workspace bars between them.
    static func splitShapePath(
        _ bounds: MenuBarSplitPillGeometry.PillBounds,
        info: MenuBarSplitShapeInfo,
        in rect: CGRect,
        leftMargin: Double,
        rightMargin: Double,
        screen: NSScreen
    ) -> NSBezierPath {
        let leading = bounds.leading
        let trailing = bounds.status.trailing
        let overflow = bounds.status.overflow
        // Keep the existing full-width merge for menus that reach the trailing items.
        // On a notched display only the overflow group can meet the application menus.
        if !leading.isEmpty, !trailing.isEmpty, leading.intersects(trailing) {
            // The application menu reaches the items: one shape for both.
            var fallbackRect = rect
            fallbackRect.origin.x += leftMargin
            fallbackRect.size.width -= (leftMargin + rightMargin)
            return shapePath(in: fallbackRect, caps: info.outerEndCaps, screen: screen)
        }

        let path = NSBezierPath()
        if !leading.isEmpty, !overflow.isEmpty, leading.intersects(overflow) {
            path.append(shapePath(in: leading.union(overflow), caps: info.outerEndCaps, screen: screen))
        } else {
            if !leading.isEmpty { path.append(shapePath(in: leading, caps: info.leading, screen: screen)) }
            if !overflow.isEmpty { path.append(shapePath(in: overflow, caps: info.trailing, screen: screen)) }
        }
        if !trailing.isEmpty { path.append(shapePath(in: trailing, caps: info.trailing, screen: screen)) }
        for bar in bounds.workspaceBars {
            path.append(shapePath(in: bar, caps: info.outerEndCaps, screen: screen))
        }
        return path
    }
}
