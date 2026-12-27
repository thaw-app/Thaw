//
//  WidgetsView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI
import Thwidgets

/// The readings, the cards and the builder for the widget icon. The icon itself lives in
/// StatusIconWidgetController and stays while the module runs.
struct WidgetsView<Header: View>: View {
    @AppStorage private var outer: StatusIconComposition.Outer
    @AppStorage private var outerSource: StatusIconComposition.Source
    @AppStorage private var center: StatusIconComposition.Center
    @AppStorage private var bottom: StatusIconComposition.Bottom
    @AppStorage private var bottomSource: StatusIconComposition.Source
    @AppStorage private var liveData: Bool
    @AppStorage private var size: StatusIconStyle.Size
    @AppStorage private var thickness: StatusIconStyle.Thickness
    @AppStorage private var statusColors: Bool
    @State private var manualSamples = StatusIconSamples()
    @State private var didRestoreSamples = false
    @State private var tab: WidgetsTab
    @State private var choices = CardChoices()
    /// Whether Thaw takes the module's requests, so the option to make them is offered.
    private let canAskForAttention: Bool
    private let overview: WidgetsOverview
    private let widget: StatusIconWidgetController
    private let isOn: Bool
    /// What Thaw's Settings puts above the rest. Nil in the module's own window.
    private let header: Header?

    init(
        controller: StatusIconWidgetController,
        overview: WidgetsOverview,
        canAskForAttention: Bool,
        isOn: Bool,
        tab: WidgetsTab = .widgets,
        header: Header?
    ) {
        _tab = State(initialValue: tab)
        widget = controller
        self.overview = overview
        self.canAskForAttention = canAskForAttention
        self.isOn = isOn
        self.header = header
        _outer = AppStorage(wrappedValue: StatusIconComposition().outer, WidgetKeys.outer, store: controller.defaults)
        _outerSource = AppStorage(wrappedValue: StatusIconComposition().outerSource, WidgetKeys.outerSource, store: controller.defaults)
        _center = AppStorage(wrappedValue: StatusIconComposition().center, WidgetKeys.center, store: controller.defaults)
        _bottom = AppStorage(wrappedValue: StatusIconComposition().bottom, WidgetKeys.bottom, store: controller.defaults)
        _bottomSource = AppStorage(wrappedValue: StatusIconComposition().bottomSource, WidgetKeys.bottomSource, store: controller.defaults)
        _liveData = AppStorage(wrappedValue: true, WidgetKeys.live, store: controller.defaults)
        _size = AppStorage(wrappedValue: StatusIconStyle().size, WidgetKeys.size, store: controller.defaults)
        _thickness = AppStorage(wrappedValue: StatusIconStyle().thickness, WidgetKeys.thickness, store: controller.defaults)
        _statusColors = AppStorage(wrappedValue: StatusIconStyle().statusColors, WidgetKeys.statusColors, store: controller.defaults)
    }

    /// The readings behind the icon are taken only while its preview shows.
    private var showsPreview: Bool {
        isOn && tab == .icon
    }

    private var composition: StatusIconComposition {
        StatusIconComposition(outer: outer, outerSource: outerSource, center: center, bottom: bottom, bottomSource: bottomSource)
    }

    private var previewState: StatusIconPreviewState {
        let samples = liveData ? widget.liveSamples : manualSamples
        let style = StatusIconStyle(size: size, thickness: thickness, statusColors: statusColors)
        return StatusIconPreviewState(composition: composition, samples: samples, isLive: liveData, style: style)
    }

    /// What was set in this window, without the live readings: the controller publishes those itself.
    private var edits: StatusIconPreviewState {
        let style = StatusIconStyle(size: size, thickness: thickness, statusColors: statusColors)
        return StatusIconPreviewState(composition: composition, samples: manualSamples, isLive: liveData, style: style)
    }

    var body: some View {
        ScrollViewReader { scroll in
            form.onChange(of: overview.openings) { scroll.scrollTo(WidgetsOverviewSection.anchor, anchor: .top) }
        }
    }

    private var form: some View {
        container
            .onDisappear { widget.isPreviewed = false }
            .onAppear {
                widget.isPreviewed = showsPreview
                if !didRestoreSamples {
                    didRestoreSamples = true
                    manualSamples = widget.storedSamples()
                }
            }
            .onChange(of: showsPreview) { widget.isPreviewed = showsPreview }
            .onChange(of: liveData) {
                widget.setLive(liveData)
                widget.refresh(with: previewState)
            }
            .onChange(of: edits) { widget.refresh(with: previewState) }
    }

    @ViewBuilder
    private var container: some View {
        if let header {
            ThawForm {
                header
                if isOn { sections }
            }
        } else {
            Form { sections }
                .formStyle(.grouped)
                .frame(width: 520)
        }
    }

    @ViewBuilder
    private var sections: some View {
        // In the header, so the form gives the tabs no card.
        ThawSection {
            ThawTabStrip(selection: $tab, tabs: WidgetsTab.allCases)
                .frame(maxWidth: .infinity)
                .padding(.bottom, ThawSpacing.base)
        } content: {
            EmptyView()
        }
        switch tab {
        case .widgets:
            WidgetsOverviewSection(overview: overview, showsIcon: header == nil)
            ThawSection("Live widgets") { CardVisibilityRows(choices) }
            if choices.hasMenuBarCards {
                ThawSection("Behavior") { CardOptionRows(choices, canAskForAttention: canAskForAttention) }
            }
        case .icon:
            iconSections
        }
    }

    @ViewBuilder
    private var iconSections: some View {
        ThawSection { IconVisibilityRow(controller: widget) }
        ThawSection("Icon builder") {
            VStack(alignment: .leading, spacing: ThawSpacing.base) {
                Text("Combine up to three indicators in one icon.")
                Text("Your design is saved automatically.")
                    .font(ThawType.caption)
                    .foregroundStyle(ThawInk.supporting)
            }
            StatusIconPreview(state: previewState)
            Button("Reset Icon") {
                let original = StatusIconComposition()
                outer = original.outer
                outerSource = original.outerSource
                center = original.center
                bottom = original.bottom
                bottomSource = original.bottomSource
                size = StatusIconStyle().size
                thickness = StatusIconStyle().thickness
                statusColors = StatusIconStyle().statusColors
                manualSamples = StatusIconSamples()
            }
        }
        ThawSection("Outer indicator") {
            ThawPicker("Shape", selection: $outer) {
                ForEach(StatusIconComposition.Outer.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            if outer != .none {
                sourcePicker("Outer reading", selection: $outerSource)
            }
        }
        ThawSection("Center symbol") {
            ThawPicker("Symbol", selection: $center) {
                ForEach(StatusIconComposition.Center.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            Text("Network follows the active connection: Wi-Fi, Ethernet, cellular, another connection, or disconnected. Bluetooth audio shows your headphones or speaker while sound plays through them, and the network otherwise. The other center symbols are decorative.")
                .font(ThawType.caption)
                .foregroundStyle(ThawInk.supporting)
        }
        ThawSection("Bottom indicator") {
            ThawPicker("Style", selection: $bottom) {
                ForEach(StatusIconComposition.Bottom.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            if bottom != .none {
                sourcePicker("Bottom reading", selection: $bottomSource)
            }
        }
        appearanceSection
        readingsSection
    }

    /// Both states of the readings toggle need explaining, so the description
    /// switches with the toggle.
    private var readingsSummary: LocalizedStringResource {
        liveData
            ? "Connection type follows the system's default route, not whether Wi-Fi is switched on."
            : "Choose a connection and move the sliders to test your icon."
    }

    private var readingsDetail: LocalizedStringResource {
        liveData
            ? "Battery, charging, Wi-Fi strength, CPU, and the audio output refresh every 2 seconds. Volume follows your Mac."
            : "Move the sliders to try other values."
    }

    private var appearanceSection: some View {
        ThawSection("Appearance") {
            ThawPicker("Size", selection: $size) {
                ForEach(StatusIconStyle.Size.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            ThawPicker("Ring thickness", selection: $thickness) {
                ForEach(StatusIconStyle.Thickness.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                Toggle("Status colors", isOn: $statusColors)
                Text("Battery turns green while charging, yellow in Low Power Mode and red below 20%. Volume turns blue while sound plays through Bluetooth.")
                    .font(ThawType.caption)
                    .foregroundStyle(ThawInk.supporting)
            }
        }
    }

    private var readingsSection: some View {
        ThawSection("Readings") {
            VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                Toggle("Use my Mac’s readings", isOn: $liveData)
                Text(readingsSummary)
                    .font(ThawType.caption)
                    .foregroundStyle(ThawInk.supporting)
                Text(readingsDetail)
                    .font(ThawType.caption)
                    .foregroundStyle(ThawInk.supporting)
            }
            if !liveData, center == .wifi {
                ThawPicker("Sample connection", selection: $manualSamples.network) {
                    ForEach(StatusIconNetwork.allCases, id: \.self) { network in
                        Text(network.title).tag(network)
                    }
                }
            }
            if !liveData, composition.activeSources.contains(.battery) {
                Toggle("Charging", isOn: $manualSamples.isCharging)
                Toggle("Low Power Mode", isOn: $manualSamples.isLowPowerMode)
            }
            if !liveData, center == .bluetooth || composition.activeSources.contains(.volume) {
                Toggle("Sound plays through Bluetooth", isOn: sampleBluetoothBinding)
            }
            // Live readings drive every source, so sliders would do nothing there.
            if !liveData {
                ForEach(previewState.sources, id: \.self) { source in
                    StatusIconSampleSlider(
                        source: source,
                        value: Binding(get: { previewState.samples[source] }, set: { manualSamples[source] = $0 })
                    )
                }
            }
        }
    }

    /// Sample mode stands in a pair of AirPods for any Bluetooth output.
    private var sampleBluetoothBinding: Binding<Bool> {
        Binding(
            get: { manualSamples.audioOutput?.isBluetooth == true },
            set: { manualSamples.audioOutput = $0 ? StatusIconAudioOutput(name: "AirPods Pro", isBluetooth: true) : nil }
        )
    }

    private func sourcePicker(_ title: LocalizedStringResource, selection: Binding<StatusIconComposition.Source>) -> some View {
        ThawPicker(title, selection: selection) {
            ForEach(StatusIconComposition.Source.allCases, id: \.self) { source in
                Text(source.title).tag(source)
            }
        }
    }
}

extension WidgetsView where Header == EmptyView {
    /// The module's own window, which it opens when no Thaw runs it.
    init(controller: StatusIconWidgetController = .shared, overview: WidgetsOverview, canAskForAttention: Bool = false, tab: WidgetsTab = .widgets) {
        self.init(controller: controller, overview: overview, canAskForAttention: canAskForAttention, isOn: true, tab: tab, header: nil)
    }
}

private struct StatusIconPreview: View {
    let state: StatusIconPreviewState

    var body: some View {
        VStack(spacing: ThawSpacing.gutter) {
            HStack(alignment: .center, spacing: ThawSpacing.section) {
                preview(size: 112, title: "Enlarged")
                preview(size: 22, title: "Actual size")
            }
            .frame(maxWidth: .infinity)
            Text(state.title)
                .font(ThawType.caption)
                .foregroundStyle(ThawInk.supporting)
            Text(state.details.joined(separator: " · "))
                .font(ThawType.caption)
            if state.composition.isEmpty {
                Text("Choose at least one indicator to make your icon visible.")
                    .font(ThawType.caption)
                    .foregroundStyle(ThawInk.supporting)
            }
        }
        .padding(.vertical, ThawSpacing.inset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.accessibilityDescription)
    }

    private func preview(size: CGFloat, title: LocalizedStringResource) -> some View {
        VStack(spacing: ThawSpacing.base) {
            CompositeStatusIcon(composition: state.composition, samples: state.samples, style: state.style)
                .frame(width: size, height: size)
                .frame(height: 112)
            Text(title)
                .font(ThawType.caption)
                .foregroundStyle(ThawInk.supporting)
        }
    }
}

private struct StatusIconSampleSlider: View {
    let source: StatusIconComposition.Source
    @Binding var value: Double

    var body: some View {
        LabeledContent {
            ThawSlider(value: $value, in: 0 ... 1, step: 0.01) {
                Text(value, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
            }
            .accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
        } label: {
            Text(source.title)
        }
    }
}
