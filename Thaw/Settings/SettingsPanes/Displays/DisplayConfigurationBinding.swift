//
//  DisplayConfigurationBinding.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

extension DisplaySettingsManager {
    /// Which saved configuration a settings control edits: one display's, or the template for new displays.
    enum ConfigurationTarget: Hashable {
        case display(String)
        case template
    }

    func configuration(for target: ConfigurationTarget) -> DisplayThawBarConfiguration {
        switch target {
        case let .display(uuid): configuration(forUUID: uuid)
        case .template: globalConfiguration
        }
    }

    /// A binding to one field of a display's or the template's configuration.
    /// A template edit never changes a display; a display edit goes through updateConfiguration(forDisplayUUID:).
    func binding<Value>(
        for target: ConfigurationTarget,
        _ keyPath: KeyPath<DisplayThawBarConfiguration, Value>,
        update: @escaping (DisplayThawBarConfiguration, Value) -> DisplayThawBarConfiguration
    ) -> Binding<Value> {
        Binding(
            get: { self.configuration(for: target)[keyPath: keyPath] },
            set: { newValue in
                switch target {
                case let .display(uuid):
                    self.updateConfiguration(forDisplayUUID: uuid) { update($0, newValue) }
                case .template:
                    self.globalConfiguration = update(self.globalConfiguration, newValue)
                }
            }
        )
    }

    /// The Thaw Bar fields a display's or the template's controls edit, each bound like binding(for:_:update:).
    func thawBarBindings(for target: ConfigurationTarget) -> ThawBarConfigurationBindings {
        ThawBarConfigurationBindings(
            alwaysShowHiddenItems: binding(for: target, \.alwaysShowHiddenItems) { $0.withAlwaysShowHiddenItems($1) },
            useThawBar: binding(for: target, \.useThawBar) { $0.withUseThawBar($1) },
            location: binding(for: target, \.thawBarLocation) { $0.withThawBarLocation($1) },
            layout: binding(for: target, \.thawBarLayout) { $0.withThawBarLayout($1) },
            gridColumns: binding(for: target, \.gridColumns) { $0.withGridColumns($1) },
            itemScale: binding(for: target, \.thawBarItemScale) { $0.withThawBarItemScale($1) },
            itemSpacing: binding(for: target, \.thawBarItemSpacing) { $0.withThawBarItemSpacing($1) },
            trimsItemMargins: binding(for: target, \.thawBarTrimsItemMargins) { $0.withThawBarTrimsItemMargins($1) },
            showsItemNames: binding(for: target, \.thawBarShowsItemNames) { $0.withThawBarShowsItemNames($1) }
        )
    }
}

/// The per-display settings ThawBarConfigurationControls edits, so a page passes one value instead of one for each.
struct ThawBarConfigurationBindings {
    var alwaysShowHiddenItems: Binding<Bool>
    var useThawBar: Binding<Bool>
    var location: Binding<ThawBarLocation>
    var layout: Binding<ThawBarLayout>
    var gridColumns: Binding<Int>
    var itemScale: Binding<Double>
    var itemSpacing: Binding<Double>
    var trimsItemMargins: Binding<Bool>
    var showsItemNames: Binding<Bool>

    /// Bindings that read one fixed configuration and ignore writes, for previews and tests.
    static func constant(_ configuration: DisplayThawBarConfiguration) -> Self {
        Self(
            alwaysShowHiddenItems: .constant(configuration.alwaysShowHiddenItems),
            useThawBar: .constant(configuration.useThawBar),
            location: .constant(configuration.thawBarLocation),
            layout: .constant(configuration.thawBarLayout),
            gridColumns: .constant(configuration.gridColumns),
            itemScale: .constant(configuration.thawBarItemScale),
            itemSpacing: .constant(configuration.thawBarItemSpacing),
            trimsItemMargins: .constant(configuration.thawBarTrimsItemMargins),
            showsItemNames: .constant(configuration.thawBarShowsItemNames)
        )
    }
}
