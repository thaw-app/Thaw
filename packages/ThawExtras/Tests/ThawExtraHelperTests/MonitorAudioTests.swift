//
//  MonitorAudioTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import ThawExtraHelper

@Suite("Monitor audio over DDC")
struct MonitorAudioTests {
    @Test("Requests carry the length flag and a checksum over both addresses")
    func requests() {
        #expect(DDCPacket.getRequest(.speakerVolume) == [0x82, 0x01, 0x62, 0xDE])
        #expect(DDCPacket.setRequest(.audioMute, value: VCPCode.muted) == [0x84, 0x03, 0x8D, 0x00, 0x01, 0x34])
    }

    @Test("A reply reads only when its checksum, result and code check out")
    func replies() {
        let volume: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x62, 0x00, 0x00, 0x64, 0x00, 0x5F, 0xED]
        #expect(DDCPacket.reading(from: volume, for: .speakerVolume) == VCPReading(current: 95, maximum: 100))
        #expect(DDCPacket.reading(from: volume, for: .audioMute) == nil)
        var damaged = volume
        damaged[9] = 0x10
        #expect(DDCPacket.reading(from: damaged, for: .speakerVolume) == nil)
        var unsupported = volume
        unsupported[3] = 0x01
        unsupported[10] ^= 0x01
        #expect(DDCPacket.reading(from: unsupported, for: .speakerVolume) == nil)
    }

    @Test("The volume maximum keeps the low byte and never scales to mute")
    func volumeMaximum() {
        #expect(MonitorAudio.volumeMaximum(reported: 100) == 100)
        #expect(MonitorAudio.volumeMaximum(reported: 0x0164) == 100)
        #expect(MonitorAudio.volumeMaximum(reported: 0x0100) == 100)
        #expect(MonitorAudio.level(of: VCPReading(current: 25, maximum: 0x0132)) == 0.5)
        #expect(MonitorAudio.value(for: 0.5, maximum: 50) == 25)
    }

    @Test("An output plays on its namesake, every monitor of its model, or the only monitor")
    func routing() {
        let names = ["MAG 272U X24", "AORUS FI27Q-P (1)", "AORUS FI27Q-P (2)"]
        #expect(MonitorAudio.monitors(playing: "MAG 272U X24", isDisplayAudio: true, among: names) == [0])
        #expect(MonitorAudio.monitors(playing: "AORUS FI27Q-P", isDisplayAudio: true, among: names) == [1, 2])
        #expect(MonitorAudio.monitors(playing: "Unknown", isDisplayAudio: true, among: names).isEmpty)
        #expect(MonitorAudio.monitors(playing: "Unknown", isDisplayAudio: true, among: ["MAG 272U X24"]) == [0])
        #expect(MonitorAudio.monitors(playing: "MAG 272U X24", isDisplayAudio: false, among: names).isEmpty)
    }

    @Test("Channels pair with displays by controller, not by registry order")
    func pairing() {
        let channel = "IOService:/AppleARMPE/arm-io@10F00000/AFKEPInterfaceServiceKextV2/dispext1:dcpav-service-epic:0/DCPAVServiceProxy"
        let framebuffer = "IOService:/AppleARMPE/arm-io@10F00000/AppleH16GFamilyIO/dispext1@88000000/IOMobileFramebufferShim"
        #expect(MonitorPairing.controller(inRegistryPath: channel) == "dispext1")
        #expect(MonitorPairing.controller(inRegistryPath: framebuffer) == "dispext1")
        #expect(MonitorPairing.controller(inRegistryPath: "IOService:/AppleARMPE/arm-io@10F00000") == nil)

        let pairs = MonitorPairing.pair(
            framebuffers: [.init(controller: "dispext0", name: "Left"), .init(controller: "dispext1", name: "Right")],
            channelControllers: ["dispext1"]
        )
        #expect(pairs.map(\.name) == ["Right"])
        #expect(pairs.map(\.channel) == [0])
    }
}
