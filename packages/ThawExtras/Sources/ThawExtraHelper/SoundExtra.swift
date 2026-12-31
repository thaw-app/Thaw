//
//  SoundExtra.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import AudioToolbox
import CoreAudio

/// The Sound stand-in: a panel like Apple's module with the output volume and the devices to pick
/// from, and a monitor's own speakers driven over DDC. CoreAudio needs no permission for any of it.
@MainActor
final class SoundExtra: NSObject {
    private let button: NSStatusBarButton
    private let label: String
    private let model = SoundPanelModel()
    private var panel: ControlCenterPanel?

    private var listeners: [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    private var watchedOutput: AudioObjectID = kAudioObjectUnknown

    init(button: NSStatusBarButton, label: String) {
        self.button = button
        self.label = label
        super.init()
    }

    func start() {
        panel = ControlCenterPanel(button: button) { [model, weak self] in
            SoundPanelView(model: model) { self?.panel?.close() }
        }
        button.target = self
        button.action = #selector(togglePanel)
        model.onLevelChange = { [weak self] in self?.refreshIcon() }
        for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDevices] {
            listen(AudioObjectID(kAudioObjectSystemObject), selector, scope: kAudioObjectPropertyScopeGlobal) { [weak self] in
                self?.audioChanged()
            }
        }
        audioChanged()
    }

    func stop() {
        panel?.close()
        for (object, address, block) in listeners {
            var address = address
            AudioObjectRemovePropertyListenerBlock(object, &address, .main, block)
        }
        listeners.removeAll()
    }

    @objc private func togglePanel() {
        model.showsInputs = NSEvent.modifierFlags.contains(.option)
        model.refresh()
        panel?.toggle()
        if panel?.isShown == true {
            Task { await model.refreshBatteries() }
        }
    }

    // MARK: Icon

    private func refreshIcon() {
        let output = AudioDevices.defaultDevice(input: false)
        let volume = model.volume ?? 1
        let headphones = output.flatMap(AudioDevices.headphonesSymbolName(of:))
        let image = NSImage(
            systemSymbolName: AudioDevices.symbolName(muted: model.isMuted, volume: volume, headphones: headphones),
            variableValue: Double(volume),
            accessibilityDescription: label
        )
        image?.isTemplate = true
        button.image = image
        button.toolTip = label
    }

    // MARK: Listening

    private func audioChanged() {
        watchOutput()
        model.refresh()
        refreshIcon()
        if panel?.isShown == true {
            panel?.resizeToFit()
            Task { await model.refreshBatteries() }
        }
    }

    /// The volume and mute listeners follow the default output device.
    private func watchOutput() {
        let output = AudioDevices.defaultDevice(input: false) ?? kAudioObjectUnknown
        guard output != watchedOutput else { return }
        listeners.removeAll { entry in
            guard entry.0 == watchedOutput else { return false }
            var address = entry.1
            AudioObjectRemovePropertyListenerBlock(entry.0, &address, .main, entry.2)
            return true
        }
        watchedOutput = output
        guard output != kAudioObjectUnknown else { return }
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            listen(output, selector, scope: kAudioDevicePropertyScopeOutput) { [model] in model.refreshLevel() }
        }
    }

    private func listen(
        _ object: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope,
        onChange: @escaping @MainActor () -> Void
    ) {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        let block: AudioObjectPropertyListenerBlock = { _, _ in
            MainActor.assumeIsolated { onChange() }
        }
        if AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr {
            listeners.append((object, address, block))
        }
    }
}
