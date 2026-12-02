//
//  ThawBarContentView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawCapture
import ThawUI

/// What the keyboard highlight has to follow: the item count and layout.
private struct KeyboardLayoutKey: Equatable {
    let count: Int
    let layout: ThawBarLayout
    let columns: Int
}

struct ThawBarContentView: View {
    let appState: AppState
    let colorManager: ThawBarColorManager
    let keyboardFocus: ThawBarKeyboardFocus
    let source: any ThawBarSource
    let menuBarManager: MenuBarManager
    @State var frame = CGRect.zero
    @State var scrollIndicatorsFlashTrigger = 0
    @State var cacheGracePeriodActive = true
    @State var loadingTimedOut = false

    let screen: NSScreen
    let section: MenuBarSection.Name

    init(
        appState: AppState,
        colorManager: ThawBarColorManager,
        keyboardFocus: ThawBarKeyboardFocus,
        source: any ThawBarSource,
        menuBarManager: MenuBarManager,
        screen: NSScreen,
        section: MenuBarSection.Name
    ) {
        self.appState = appState
        self.colorManager = colorManager
        self.keyboardFocus = keyboardFocus
        self.source = source
        self.menuBarManager = menuBarManager
        self.screen = screen
        self.section = section
    }

    private var configuration: MenuBarAppearanceConfigurationV2 {
        appState.appearanceManager.configuration
    }

    private var thawBarAppearance: ResolvedThawBarAppearance {
        configuration.resolvedThawBarAppearance
    }

    private var displaySettings: DisplaySettingsManager {
        appState.settings.displaySettings
    }

    var layout: ThawBarLayout {
        displaySettings.configuration(for: screen.displayID).thawBarLayout
    }

    var gridColumns: Int {
        displaySettings.configuration(for: screen.displayID).gridColumns
    }

    var itemSpacing: CGFloat {
        itemSizing.itemSpacing(points: displaySettings.configuration(for: screen.displayID).thawBarItemSpacing)
    }

    private var horizontalPadding: CGFloat {
        ThawSpacing.base
    }

    private var verticalPadding: CGFloat {
        screen.hasNotch && thawBarAppearance.hasRoundedShape ? 2 : 0
    }

    var contentHeight: CGFloat {
        let menuBarHeight = screen.getMenuBarHeightEstimate()
        if configuration.shapeKind != .noShape, configuration.isInset, screen.hasNotch {
            return menuBarHeight - appState.appearanceManager.menuBarInsetAmount * 2
        }
        return menuBarHeight
    }

    var itemMaxHeight: CGFloat? {
        // Preserve native icon height regardless of shape insets; the clip trims overflow.
        let menuBarHeight = screen.getMenuBarHeightEstimate()
        return menuBarHeight > 0 ? menuBarHeight : nil
    }

    /// Cap vertical and grid content to keep the panel within the visible screen.
    private var maxContentHeight: CGFloat {
        let menuBarHeight = screen.getMenuBarHeightEstimate()
        let available = (screen.frame.maxY - menuBarHeight) - screen.visibleFrame.minY
        let totalPadding: CGFloat = 10 + verticalPadding * 2
        return max(available - totalPadding, contentHeight)
    }

    private func totalContentHeight(items: [MenuBarItem]) -> CGFloat {
        switch layout {
        case .horizontal:
            return contentHeight
        case .vertical:
            return CGFloat(items.count) * itemRowHeight
        case .grid:
            let rowCount = Int(ceil(Double(items.count) / Double(gridColumns)))
            return CGFloat(rowCount) * itemRowHeight
        }
    }

    private var clipShape: ThawBarBorderShape {
        ThawBarBorderShape.thawBarClip(height: contentHeight, roundness: thawBarAppearance.cornerRoundness)
    }

    func itemView(for item: MenuBarItem, image: MenuBarItemDisplayImage?, at index: Int) -> ThawBarItemView {
        ThawBarItemView(
            source: source,
            menuBarManager: menuBarManager,
            entry: ThawBarEntry(item: item),
            section: section,
            displayID: screen.displayID,
            sizing: itemSizing,
            tooltipDelay: appState.settings.visibility.tooltipDelay,
            displayImage: image,
            isKeyboardFocused: keyboardFocus.index == index,
            activationRequest: keyboardFocus.activationRequest,
            onPointerEntered: { keyboardFocus.pointerEntered(index) }
        )
    }

    /// Resolve each picture once by tag, shared by layout measurement and drawing.
    func resolvedImages(items: [MenuBarItem]) -> [MenuBarItemTag: MenuBarItemDisplayImage] {
        items.reduce(into: [MenuBarItemTag: MenuBarItemDisplayImage]()) { images, item in
            images[item.tag] = source.picture(for: ThawBarEntry(item: item))
        }
    }

    var body: some View {
        // Pictures are keyed by item tag, so the layout works with the entries' items.
        let items = source.entries(on: screen.displayID).map(\.item)
        ZStack {
            ThawBarChrome(
                colorManager: colorManager,
                menuBarManager: menuBarManager,
                screen: screen,
                appearance: thawBarAppearance,
                overridesMenuBar: configuration.thawBarAppearance.overridesMenuBar,
                shape: clipShape
            ) {
                Group {
                    if layout == .horizontal {
                        content(items: items).frame(height: contentHeight)
                    } else {
                        content(items: items)
                            .frame(height: min(totalContentHeight(items: items), maxContentHeight))
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
            }

            if thawBarAppearance.hasBorder {
                // Trace the clip; omit the square-corner top edge to avoid the display's rounded-corner clipping.
                ThawBarBorderShape.thawBarBorder(
                    height: contentHeight,
                    roundness: thawBarAppearance.cornerRoundness,
                    borderWidth: CGFloat(thawBarAppearance.borderWidth)
                )
                .stroke(lineWidth: CGFloat(thawBarAppearance.borderWidth))
                .foregroundStyle(Color(cgColor: thawBarAppearance.borderColor))
            }
        }
        // The 5pt inset is what makes this read as a floating bar.
        .padding(5)
        // The panel supplies the shadow; another here enters its alpha mask and adds a second contour.
        .frame(maxWidth: screen.frame.width)
        .fixedSize(horizontal: true, vertical: layout == .horizontal)
        // Keep keyboard focus in range and map arrows to the current layout.
        .onChange(of: KeyboardLayoutKey(count: items.count, layout: layout, columns: gridColumns), initial: true) { _, key in
            let arrangement: ThawBarKeyboardFocus.Arrangement = switch key.layout {
            case .horizontal: .row
            case .vertical: .column
            case .grid: .grid(columns: key.columns)
            }
            keyboardFocus.update(itemCount: key.count, arrangement: arrangement)
        }
        .onChange(of: thawBarAppearance, initial: true) { _, appearance in
            menuBarManager.thawBarPanelIfCreated?.hasShadow = appearance.hasShadow || appearance.backgroundHasShadow
            menuBarManager.thawBarPanelIfCreated?.invalidateShadow()
        }
        .onAppear {
            Self.diagLog.notice("""
            ThawBarContentView appeared: \
            displayID=\(screen.displayID) \
            backingScaleFactor=\(Double(screen.backingScaleFactor)) \
            hasNotch=\(screen.hasNotch) \
            contentHeight=\(Double(contentHeight)) \
            itemMaxHeight=\(Double(itemMaxHeight ?? 0)) itemScale=\(Double(itemSizing.scale)) \
            menuBarHeight=\(Double(screen.getMenuBarHeightEstimate())) \
            layout=\(String(describing: layout)) \
            items=\(items.count) \
            section=\(section.logString)
            """)
        }
        .onFrameChange(update: $frame)
        .task(id: section) {
            cacheGracePeriodActive = true
            loadingTimedOut = false
            try? await Task.sleep(for: .milliseconds(600))
            cacheGracePeriodActive = false
            try? await Task.sleep(for: .seconds(2))
            loadingTimedOut = true
        }
    }

    static let diagLog = DiagLog(category: "ThawBar.Content")

    @ViewBuilder
    private func content(items: [MenuBarItem]) -> some View {
        // App-icon fallbacks keep the bar usable with Accessibility alone, without a screen-recording gate.
        if section == .alwaysHidden || section == .hidden, items.isEmpty {
            emptySectionRow(items: items)
        } else if !source.hasFoundItems {
            notFoundRow
        } else if !source.canShowPictures {
            unableToShowRow(items: items)
        } else {
            arrangedItems(items)
        }
    }
}
