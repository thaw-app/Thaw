//
//  MenuBarAppearanceEditor.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Shared by the Appearance pane and standalone popover; Location selects the surrounding chrome.
struct MenuBarAppearanceEditor: View {
    enum Location {
        /// Inside the settings window, alongside the other panes.
        case settings
        /// The standalone popover supplies its own title and bottom bar.
        case panel
    }

    @Environment(AppState.self) var appState
    @Bindable var appearanceManager: MenuBarAppearanceManager
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.undoManager) private var undoManager
    @State private var history = AppearanceEditHistory()
    @State private var isResetAlertPresented = false
    @State private var editingAppearance = SystemAppearance.current
    @State private var systemAppearance = SystemAppearance.current
    @State private var reducesTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    @State private var showsMenuBarBackground = MenuBarBackgroundSetting.isOn()
    @State private var fillTab = AppearanceFillKind.shapeFill

    let location: Location
    let onDone: (() -> Void)?

    /// Read shorthand only; bindings go through edited.
    private var configuration: MenuBarAppearanceConfigurationV2 { appearanceManager.editedConfiguration }

    /// The look the controls change, with each change kept as an undo step.
    private var edited: Binding<MenuBarAppearanceConfigurationV2> {
        Binding(
            get: { appearanceManager.editedConfiguration },
            set: { history.edit($0, on: appearanceManager, undoManager: undoManager) }
        )
    }

    private var hasShape: Bool { configuration.shapeKind != .noShape }

    private var isMenuBarHiddenBySystem: Bool { appState.menuBarManager.isMenuBarHiddenBySystemUserDefaults }

    private var hasCustomConfiguration: Bool { configuration != .defaultConfiguration }

    var body: some View {
        switch location {
        case .settings:
            editor
        case .panel:
            EditorPanelChrome("Appearance") {
                editor
            } bottomBar: {
                panelBottomBar
            }
        }
    }
}

extension MenuBarAppearanceEditor {
    @ViewBuilder private var editor: some View {
        if isMenuBarHiddenBySystem {
            hiddenMenuBarNotice
        } else {
            editorForm
                .scrollEdgeEffectStyle(.automatic, for: .vertical)
        }
    }

    /// Which look the page edits, the shared one or this Space's own, first on the page.
    private var scopeSection: some View {
        ThawSection {
            AppearanceScopeLine(scope: AppearanceEditingScope(manager: appearanceManager)) {
                switch AppearanceEditingScope(manager: appearanceManager) {
                case .shared:
                    record("Give This Space Its Own Look") { appearanceManager.saveOverrideForActiveSpace() }
                case .space:
                    record("Stop Using Own Look") { appearanceManager.removeOverrideForActiveSpace() }
                }
            }
        }
    }

    /// Runs a change that is one undo step of its own, named for the Edit menu.
    private func record(_ name: String.LocalizationValue, _ change: () -> Void) {
        history.perform(String(localized: name), on: appearanceManager, undoManager: undoManager, change: change)
    }

    /// Auto-hiding leaves no menu bar for Thaw to paint, so replace the editor with a notice.
    private var hiddenMenuBarNotice: some View {
        VStack(spacing: ThawSpacing.base) {
            Text("\(Constants.displayName) can’t change the look of a menu bar that macOS hides automatically.")
            Text("Turn off “Automatically hide and show the menu bar” in System Settings \(Constants.menuArrow) Menu Bar.")
                .foregroundStyle(ThawInk.supporting)
        }
        .font(ThawType.body)
        .multilineTextAlignment(.center)
        .padding(ThawSpacing.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var editorForm: some View {
        ThawForm {
            if let notice = MenuBarAppearanceNotice.mostImportant(
                saveFailure: appearanceManager.lastPersistenceFailure,
                reducesTransparency: reducesTransparency,
                showsMenuBarBackground: showsMenuBarBackground
            ) {
                MenuBarAppearanceNoticeView(notice: notice)
            }

            if location == .settings {
                scopeSection
            }

            if configuration.isDynamic {
                appearanceModePicker
            }

            // Shape determines which fill controls are available.
            ThawSection {
                ThawTabStrip(selection: edited.shapeKind, tabs: MenuBarShapeKind.allCases)
                    .settingsSearchAnchor("appearance.shape")
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Shape")
            } content: {
                MenuBarShapePicker(configuration: edited)
                insetToggle
            } footer: {
                VStack(alignment: .leading, spacing: ThawSpacing.compact) {
                    Text(configuration.shapeKind.caption)
                    Text("Your menu bar changes as you edit.")
                }
            }

            if hasShape {
                // The two fills share their controls, so one shows at a time.
                SettingsPaneTabs(selection: $fillTab, tabs: [.shapeFill, .background], tabForDisclosure: AppearanceFillKind.init)
                switch fillTab {
                case .shapeFill:
                    fillSection(footer: "Fills the shape.", kind: .shapeFill)
                case .background:
                    fillSection(footer: "Fills the whole menu bar. The shape is drawn on top.", kind: .background)
                }
            } else {
                fillSection("Menu bar", footer: "Fills the whole menu bar.", kind: .background)
            }

            if case .settings = location {
                screenCornersSection.fullModeOnly()
            }

            advancedSection
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)) { _ in
            reducesTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        }
        // Read on the form, which is always there, so the switch turned on in System Settings is seen on return.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            showsMenuBarBackground = MenuBarBackgroundSetting.isOn()
        }
        .onReceive(NSApp.publisher(for: \.effectiveAppearance)) { _ in
            systemAppearance = .current
        }
        .onChange(of: configuration.isDynamic) { _, isDynamic in
            if isDynamic {
                editingAppearance = systemAppearance
            }
        }
        .alert("Reset Appearance", isPresented: $isResetAlertPresented) {
            Button("Cancel", role: .cancel) { /* The alert dismisses itself; cancelling needs no other work. */ }
            Button("Reset", role: .destructive) {
                record("Reset Appearance") { appearanceManager.editedConfiguration = .defaultConfiguration }
            }
        } message: {
            // The undo steps go when the window closes, so a reset still asks first.
            Text("Your menu bar’s shape, colors and border go back to the defaults. You can undo this with Command-Z.")
        }
        .background {
            if let undoManager {
                Color.clear.modifier(LayoutUndoShortcuts(undoManager: undoManager))
            }
        }
    }

    /// Keep look-selection policy at the end so appearance editing leads the pane.
    private var advancedSection: some View {
        ThawSection {
            Text("Advanced")
        } content: {
            dynamicAppearanceToggle
            BuiltInDisplayOnlyToggle(settings: appState.settings.appearance).fullModeOnly()
            if case .settings = location {
                removeOwnLooksRow
                if hasCustomConfiguration {
                    Button("Reset Appearance…", role: .destructive) {
                        isResetAlertPresented = true
                    }
                    .settingsSearchAnchor("appearance.reset")
                }
            }
        } footer: {
            VStack(alignment: .leading, spacing: ThawSpacing.tight) {
                if case .settings = location, appState.settings.general.enableSecondaryContextMenu {
                    Text("Right-click an empty part of the menu bar to edit the look without opening Settings.")
                }
            }
        }
        .buttonStyle(.settingsGlass)
    }

    /// Switching the current Space's look is at the top of the page; dropping every Space's own look is here.
    @ViewBuilder private var removeOwnLooksRow: some View {
        let count = appearanceManager.spaceOverrides.count
        if count > 1 {
            LabeledContent("Own looks") {
                Button("Remove from All \(count) Spaces") {
                    record("Remove Own Looks") { appearanceManager.removeAllSpaceOverrides() }
                }
            }
            .annotation("Every Space goes back to the shared look.")
        }
    }

    /// Corners are global across displays, unlike the per-appearance and per-Space menu bar look.
    private var screenCornersSection: some View {
        @Bindable var corners = appState.settings.appearance
        return ThawSection {
            Text("Screen corners")
        } content: {
            Toggle("Round screen corners", isOn: $corners.roundScreenCorners)
                .settingsSearchAnchor("appearance.roundScreenCorners")
            if corners.roundScreenCorners {
                LabeledContent("Radius") {
                    ThawSlider(value: $corners.screenCornerRadius, in: 4 ... 24, step: 1) {
                        Text("\(Int(corners.screenCornerRadius)) pt").monospacedDigit()
                    }
                }
            }
        } footer: {
            Text("Draws black over the corners of every display, so they look rounded.")
        }
    }

    private var dynamicAppearanceToggle: some View {
        Toggle("Separate looks for Light and Dark Mode", isOn: edited.isDynamic)
            .settingsSearchAnchor("appearance.isDynamic")
            .annotation("Choose which one you're editing at the top of this pane.")
    }

    private var appearanceModePicker: some View {
        ThawSection {
            LabeledContent("Editing") {
                HStack(spacing: ThawSpacing.base) {
                    ThawPillPicker(selection: $editingAppearance, options: [
                        ThawPillPicker.Option(.light, title: "Light", systemImage: "sun.max"),
                        ThawPillPicker.Option(.dark, title: "Dark", systemImage: "moon"),
                    ])
                    .accessibilityLabel("Editing")

                    if systemAppearance != editingAppearance {
                        HoldToPreviewButton(previewedAppearance: editingAppearance)
                    }

                    copyMenu
                }
            }
        }
    }

    /// Bind to static settings or the picked light/dark mode when dynamic appearance is enabled.
    private var editedPartialConfiguration: Binding<MenuBarAppearancePartialConfiguration> {
        let keyPath: WritableKeyPath<MenuBarAppearanceConfigurationV2, MenuBarAppearancePartialConfiguration> =
            if !configuration.isDynamic {
                \.staticConfiguration
            } else {
                switch editingAppearance {
                case .light: \.lightModeConfiguration
                case .dark: \.darkModeConfiguration
                }
            }
        return edited[dynamicMember: keyPath]
    }

    /// Copies one mode's look over the other's, as one undo step.
    private var copyMenu: some View {
        ThawMenu {
            Button("Copy Light to Dark") {
                record("Copy Light to Dark") { appearanceManager.editedConfiguration = configuration.copyingMode(.light) }
            }
            Button("Copy Dark to Light") {
                record("Copy Dark to Light") { appearanceManager.editedConfiguration = configuration.copyingMode(.dark) }
            }
        } title: {
            Text("Copy")
        }
        .disabled(configuration.lightModeConfiguration == configuration.darkModeConfiguration)
        .help(configuration.lightModeConfiguration == configuration.darkModeConfiguration ? Text("Light and Dark already look the same.") : Text("Copy one mode’s look over the other’s."))
    }

    /// The bottom bar's contents; EditorPanelChrome lays them out.
    @ViewBuilder private var panelBottomBar: some View {
        Button("Done") {
            if let onDone {
                onDone()
            } else {
                dismissWindow()
            }
        }
        .buttonStyle(.thawProminent)
        .keyboardShortcut(.defaultAction)

        Spacer()

        if !isMenuBarHiddenBySystem, hasCustomConfiguration {
            Button("Reset…") {
                isResetAlertPresented = true
            }
        }
    }

    /// A fill's controls; a fill picked from the tabs takes no title, since the tab names it.
    @ViewBuilder
    private func fillSection(_ title: LocalizedStringKey? = nil, footer: LocalizedStringKey, kind: AppearanceFillKind) -> some View {
        let editor = UnlabeledAppearanceFillEditor(configuration: editedPartialConfiguration, fillKind: kind)
        if let title {
            ThawSection {
                Text(title)
            } content: {
                editor
            } footer: {
                Text(footer)
            }
        } else {
            ThawSection {
                editor
            } footer: {
                Text(footer)
            }
        }
    }

    @ViewBuilder private var insetToggle: some View {
        if hasShape {
            Toggle("Inset on notched displays", isOn: edited.isInset)
                .settingsSearchAnchor("appearance.isInset")
                .annotation("Shrinks the shape slightly so it sits below the notch.")
        }
    }
}

// MARK: - Appearance Fill Editor

private nonisolated enum AppearanceFillKind: ThawTab {
    case background
    case shapeFill

    var title: LocalizedStringResource {
        switch self {
        case .shapeFill: "Inside the Shape"
        case .background: "Behind the Shape"
        }
    }

    var systemImage: String {
        switch self {
        case .shapeFill: "capsule.inset.filled"
        case .background: "rectangle.inset.filled"
        }
    }

    /// The fill a search result opens.
    init?(_ disclosure: AppNavigationState.SettingsDisclosure) {
        switch disclosure {
        case .appearanceInsideShape: self = .shapeFill
        case .appearanceBehindShape: self = .background
        default: return nil
        }
    }
}

/// Maps parallel background and shape-fill fields so shared controls need no per-kind switches.
private struct FillSurfaceFields {
    typealias Configuration = MenuBarAppearancePartialConfiguration

    /// Accessibility label, hidden visually because the surrounding section already names the surface.
    let colorLabel: LocalizedStringResource

    let opacity: WritableKeyPath<Configuration, Double>
    let glassStyle: WritableKeyPath<Configuration, MenuBarGlassStyle>
    let glassIsColored: WritableKeyPath<Configuration, Bool>
    let usesAccentColor: WritableKeyPath<Configuration, Bool>
    let glassIsTinted: WritableKeyPath<Configuration, Bool>
    let color: WritableKeyPath<Configuration, CGColor>
    let gradient: WritableKeyPath<Configuration, ThawGradient>
    let hasShadow: WritableKeyPath<Configuration, Bool>
    let hasBorder: WritableKeyPath<Configuration, Bool>
    let borderColor: WritableKeyPath<Configuration, CGColor>
    let borderWidth: WritableKeyPath<Configuration, Double>
    /// Only the shape's border has a style; the background's is a single rule.
    var borderStyle: WritableKeyPath<Configuration, MenuBarBorderStyle>?
}

/// Background and shape fill share controls backed by parallel configuration fields.
private struct UnlabeledAppearanceFillEditor: View {
    @Binding var configuration: MenuBarAppearancePartialConfiguration
    let fillKind: AppearanceFillKind
    var isThawBarLook = false

    var body: some View {
        stylePicker
        if style == .gradient {
            gradientAngleSlider
        }
        if style == .glass {
            GlassFinishPicker(style: binding(fields.glassStyle), isTinted: binding(fields.glassIsTinted))
        }
        if showsGlassColor {
            glassTintControls
        }
        if showsOpacity {
            opacitySlider
        }
        // No style means no surface to shade or outline.
        if style != .none {
            Toggle("Shadow", isOn: binding(fields.hasShadow))
            // Keep border controls together without repeating the label on a second row.
            LabeledContent("Border") {
                HStack(spacing: ThawSpacing.base) {
                    if configuration[keyPath: fields.hasBorder] {
                        if let borderStyle = fields.borderStyle {
                            borderStylePicker(borderStyle)
                        }
                        borderWidthPicker
                        ColorPicker("Border color", selection: binding(fields.borderColor), supportsOpacity: true)
                            .labelsHidden()
                    }
                    Toggle("Border", isOn: binding(fields.hasBorder))
                        .labelsHidden()
                }
            }
            if fillKind == .shapeFill {
                MenuBarBeamPicker(beam: $configuration.beam, isThawBarLook: isThawBarLook)
            }
        }
    }

    private var stylePicker: some View {
        LabeledContent("Style") {
            HStack {
                Group {
                    switch fillKind {
                    case .background:
                        ThawPicker("Background", selection: $configuration.backgroundKind) {
                            ForEach(MenuBarBackgroundKind.allCases, id: \.self) { kind in
                                Text(kind.localized).tag(kind)
                            }
                        }
                        .settingsSearchAnchor("appearance.background")
                    case .shapeFill:
                        ThawPicker("Shape fill", selection: $configuration.tintKind) {
                            ForEach(MenuBarTintKind.allCases) { kind in
                                Text(kind.localized).tag(kind)
                            }
                        }
                        .settingsSearchAnchor("appearance.shapeFill")
                    }
                }
                .labelsHidden()

                fillColorControls
            }
            .frame(height: 24)
        }
    }

    /// Only solid and gradient own colors; glass and adaptive derive them, and none paints nothing.
    @ViewBuilder
    private var fillColorControls: some View {
        switch style {
        case .solid:
            accentAwareColorPicker(fields.colorLabel)
        case .gradient:
            ThawGradientPicker(fields.colorLabel, gradient: binding(fields.gradient), supportsOpacity: false)
                .labelsHidden()
        case .none, .glass, .adaptive:
            EmptyView()
        }
    }

    private var gradientAngleSlider: some View {
        LabeledContent("Angle") {
            ThawSlider(
                value: binding(fields.gradient).angle,
                in: 0 ... 360,
                step: 1,
                showsValue: false
            ) {
                Text("\(Int(configuration[keyPath: fields.gradient].angle.rounded()))°")
            }
            .help("0° runs top to bottom, 90° left to right")
        }
    }

    @ViewBuilder
    private var glassTintControls: some View {
        Toggle("Add color", isOn: binding(fields.glassIsColored))
        if configuration[keyPath: fields.glassIsColored] {
            LabeledContent("Tint color") {
                accentAwareColorPicker("Tint color")
            }
        }
    }

    /// Hide the color well when following the accent, since System Settings supplies the color.
    private func accentAwareColorPicker(_ label: LocalizedStringResource) -> some View {
        HStack(spacing: ThawSpacing.base) {
            Toggle("Accent", isOn: binding(fields.usesAccentColor))
                .toggleStyle(.checkbox)
                .help("Follow the accent color set in System Settings \(Constants.menuArrow) Appearance")
            if !configuration[keyPath: fields.usesAccentColor] {
                ColorPicker(label, selection: binding(fields.color), supportsOpacity: false)
                    .labelsHidden()
            }
        }
    }

    private var opacitySlider: some View {
        LabeledContent("Opacity") {
            ThawSlider(
                value: binding(fields.opacity),
                in: 0 ... 1,
                step: 0.05,
                showsValue: false
            ) {
                Text(configuration[keyPath: fields.opacity], format: .percent.precision(.fractionLength(0)))
            }
        }
    }

    private func borderStylePicker(_ keyPath: WritableKeyPath<MenuBarAppearancePartialConfiguration, MenuBarBorderStyle>) -> some View {
        ThawPillPicker("Border style", selection: binding(keyPath), values: MenuBarBorderStyle.allCases, title: \.localized)
            .labelsHidden()
    }

    private var borderWidthPicker: some View {
        ThawPillPicker(selection: binding(fields.borderWidth), options: [
            ThawPillPicker.Option(1.0, title: "1 pt"),
            ThawPillPicker.Option(2.0, title: "2 pt"),
            ThawPillPicker.Option(3.0, title: "3 pt"),
        ])
        .accessibilityLabel("Border width")
    }

    // MARK: Surface plumbing

    private var fields: FillSurfaceFields {
        switch fillKind {
        case .background:
            FillSurfaceFields(
                colorLabel: "Background",
                opacity: \.backgroundOpacity,
                glassStyle: \.backgroundGlassStyle,
                glassIsColored: \.backgroundGlassIsColored,
                usesAccentColor: \.backgroundUsesAccentColor,
                glassIsTinted: \.backgroundGlassIsTinted,
                color: \.backgroundColor,
                gradient: \.backgroundGradient,
                hasShadow: \.backgroundHasShadow,
                hasBorder: \.backgroundHasBorder,
                borderColor: \.backgroundBorderColor,
                borderWidth: \.backgroundBorderWidth
            )
        case .shapeFill:
            FillSurfaceFields(
                colorLabel: "Shape fill",
                opacity: \.tintOpacity,
                glassStyle: \.tintGlassStyle,
                glassIsColored: \.tintGlassIsColored,
                usesAccentColor: \.tintUsesAccentColor,
                glassIsTinted: \.tintGlassIsTinted,
                color: \.tintColor,
                gradient: \.tintGradient,
                hasShadow: \.hasShadow,
                hasBorder: \.hasBorder,
                borderColor: \.borderColor,
                borderWidth: \.borderWidth,
                borderStyle: \.borderStyle
            )
        }
    }

    /// The selected style, folded across the two kind enums.
    private var style: FillStyle {
        switch fillKind {
        case .background:
            switch configuration.backgroundKind {
            case .none: .none
            case .solid: .solid
            case .gradient: .gradient
            case .glass: .glass
            case .adaptive: .adaptive
            }
        case .shapeFill:
            switch configuration.tintKind {
            case .noTint: .none
            case .solid: .solid
            case .gradient: .gradient
            case .glass: .glass
            case .adaptive, .adaptiveGradient: .adaptive
            }
        }
    }

    /// Glass opacity controls tint strength, so show it only for tinted glass.
    private var showsOpacity: Bool {
        switch style {
        case .none: false
        case .glass: showsGlassColor && configuration[keyPath: fields.glassIsColored]
        case .solid, .gradient, .adaptive: true
        }
    }

    private var showsGlassColor: Bool {
        style == .glass && MenuBarGlassFinish(
            style: configuration[keyPath: fields.glassStyle],
            isTinted: configuration[keyPath: fields.glassIsTinted]
        ).usesTint
    }

    private func binding<Value>(
        _ keyPath: WritableKeyPath<MenuBarAppearancePartialConfiguration, Value>
    ) -> Binding<Value> {
        Binding(
            get: { configuration[keyPath: keyPath] },
            set: { configuration[keyPath: keyPath] = $0 }
        )
    }
}

// MARK: - Thaw Bar Appearance Editor

/// The Thaw Bar's own look, shown on the Thaw Bar pane next to its preview.
struct ThawBarAppearanceEditor: View {
    @Binding var configuration: MenuBarAppearanceConfigurationV2

    private var fillConfiguration: Binding<MenuBarAppearancePartialConfiguration> {
        Binding(
            get: { configuration.thawBarAppearance.fillConfiguration },
            set: { configuration.thawBarAppearance.fillConfiguration = $0 }
        )
    }

    private var isEnabled: Binding<Bool> {
        Binding(
            get: { configuration.thawBarAppearance.overridesMenuBar },
            set: { isOn in
                if isOn {
                    configuration.thawBarAppearance = ThawBarAppearance(
                        seededFrom: configuration.resolvedThawBarAppearance
                    )
                } else {
                    configuration.thawBarAppearance.overridesMenuBar = false
                }
            }
        )
    }

    var body: some View {
        ThawSection("Look") {
            Toggle("Own look", isOn: isEnabled)
                .annotation("Off, the \(Constants.displayName) Bar uses the menu bar's look from the Appearance pane.")

            if configuration.thawBarAppearance.overridesMenuBar {
                CornersSlider(roundness: $configuration.thawBarAppearance.cornerRoundness)
            }
        }
        if configuration.thawBarAppearance.overridesMenuBar {
            ThawSection {
                Text("Fill")
            } content: {
                UnlabeledAppearanceFillEditor(configuration: fillConfiguration, fillKind: .background)
            }
            ThawSection {
                Text("Tint")
            } content: {
                UnlabeledAppearanceFillEditor(configuration: fillConfiguration, fillKind: .shapeFill, isThawBarLook: true)
            } footer: {
                Text("Drawn over the fill.")
            }
        }
    }
}
