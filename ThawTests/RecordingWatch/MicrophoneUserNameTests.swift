//
//  MicrophoneUserNameTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@Suite("Microphone user name")
struct MicrophoneUserNameTests {
    @Test(
        "A process inside an app bundle is named after the outermost app",
        arguments: [
            "/Applications/Example.app/Contents/Frameworks/Example Helper.app/Contents/MacOS/Example Helper",
            "/Applications/Example.app/Contents/Frameworks/Kit.framework/Helpers/Example Helper (Renderer).app/Contents/MacOS/Example Helper (Renderer)",
            "/Applications/Utilities/Example.app/Contents/XPCServices/Recorder.xpc/Contents/MacOS/Recorder",
            "/Applications/Example.app/Contents/MacOS/example-cli",
        ]
    )
    func namedAfterTheContainingApp(path: String) {
        #expect(MicrophoneUser.containingAppName(executablePath: path) == "Example")
    }

    @Test(
        "A process outside any app bundle has no app name, also in a folder that is only named like one",
        arguments: ["/usr/libexec/exampled", "/Users/Shared/Tools.app/bin/recorder"]
    )
    func noAppName(path: String) {
        #expect(MicrophoneUser.containingAppName(executablePath: path) == nil)
    }

    @Test("Only macOS's own speech service is left out of the microphone's users")
    func leavesOutTheSpeechService() {
        #expect(MicrophoneUser.isSystemListener(bundleIdentifier: "com.apple.CoreSpeech"))
        #expect(!MicrophoneUser.isSystemListener(bundleIdentifier: "com.apple.VoiceMemos"))
        #expect(!MicrophoneUser.isSystemListener(bundleIdentifier: nil))
    }

    @Test("A running process's executable is read, and a missing one's is not")
    func readsExecutablePath() throws {
        let own = try #require(RecordingDeviceProbe.executablePath(of: getpid()))
        #expect(URL(filePath: own).resolvingSymlinksInPath() == Bundle.main.executableURL?.resolvingSymlinksInPath())
        #expect(RecordingDeviceProbe.executablePath(of: -1) == nil)
    }
}
