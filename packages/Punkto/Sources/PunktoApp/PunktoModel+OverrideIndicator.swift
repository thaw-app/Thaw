//
//  PunktoModel+OverrideIndicator.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import PunktoEngine

extension PunktoModel {
    /// Turning it on moves the indicator to Hidden. Turning it off moves it back, unless the user had hidden it before.
    func setHidesOverrideIndicator(_ isOn: Bool) async {
        defer { hidesOverrideIndicator = environment.hidesOverrideIndicator() }
        guard await environment.setHidesOverrideIndicator(isOn) else { return }
        // Recording the choice takes a moment, in which the switch can be flipped again. The last flip decides.
        guard environment.hidesOverrideIndicator() == isOn else { return }
        let indicator = [PunktoOverrideIndicator.bundleID]
        if isOn, !hidden.contains(PunktoOverrideIndicator.bundleID) {
            environment.setMovedOverrideIndicator(true)
            setHidden(true, for: indicator)
        } else if !isOn, environment.movedOverrideIndicator() {
            environment.setMovedOverrideIndicator(false)
            setHidden(false, for: indicator)
        }
    }
}

extension PunktoModel.Environment {
    /// Saves the panel's choice, asking for the file first when Punkto can't write it, and tells the menu bar process.
    static func chooseOverrideIndicator(_ isOn: Bool, in defaults: UserDefaults) async -> Bool {
        let file = PickedFileAccess.overrideIndicatorSwitches
        var isSaved = false
        if isOn, !PunktoOverrideIndicator.canChange(file: file) {
            // The choice is saved before the picker counts as closed, which can end this process.
            await PunktoPanelProcess.pickFile {
                guard file.requestAccessViaOpenPanel(), PunktoOverrideIndicator.canChange(file: file) else { return }
                isSaved = await PunktoOverrideIndicator.choose(true, in: defaults)
            }
        } else {
            isSaved = await PunktoOverrideIndicator.choose(isOn, in: defaults)
        }
        if isSaved { PunktoSignal.choicesChanged.post() }
        return isSaved
    }
}

extension PickedFileAccess {
    /// The one file macOS keeps the override indicator's Live Activity switches in.
    static let overrideIndicatorSwitches = PickedFileAccess(
        fileURL: PunktoOverrideIndicator.fileURL,
        bookmarkKey: "OverrideIndicatorSwitchesBookmark",
        title: String(localized: "Grant Access to the Override Indicator's Settings", bundle: .module),
        message: String(localized: "Select “com.apple.universalaccess.plist” to let Punkto keep the override indicator hidden. Punkto gets access to this one file only.", bundle: .module),
        prompt: String(localized: "Grant Access", bundle: .module)
    )
}
