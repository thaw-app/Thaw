//
//  CacheSightingsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Testing
@testable import Thaw

/// lastInCache stays bounded: recording pills are never kept, and the oldest sightings go past its capacity.
@MainActor
@Suite("Cache sightings stay bounded")
struct CacheSightingsTests {
    private static func item(_ namespace: String, _ title: String, windowID: CGWindowID) -> MenuBarItem {
        ItemsFixture.item(title, tag: MenuBarItemTag(namespace: .string(namespace), title: title), x: 1500, windowID: windowID)
    }

    @Test("A recording pill is not kept, while an app's item is")
    func recordingPillIsSkipped() {
        let sightings = CacheSightings()
        let seen = Date(timeIntervalSince1970: 1000)
        let pill = "av-module-pill-7E57AEA0-BD99-4C0F-B332-2C6156E2978E"
        sightings.recordPublished([
            Self.item("com.apple.MenuBarAgent", pill, windowID: 1),
            Self.item("com.example.app", "Item-0", windowID: 2),
        ], at: seen)
        #expect(sightings.lastInCache("com.apple.MenuBarAgent:\(pill)") == nil)
        #expect(sightings.lastInCache("com.example.app:Item-0") == seen)
    }

    @Test("Past its capacity the identifiers seen longest ago are dropped")
    func oldestSightingsAreDropped() {
        let sightings = CacheSightings()
        let capacity = CacheSightings.lastInCacheCapacity
        for index in 0 ... capacity {
            let item = Self.item("com.example.app\(index)", "Item-0", windowID: CGWindowID(index + 1))
            sightings.recordPublished([item], at: Date(timeIntervalSince1970: TimeInterval(1000 + index)))
        }
        #expect(sightings.lastInCache("com.example.app0:Item-0") == nil)
        #expect(sightings.lastInCache("com.example.app1:Item-0") == Date(timeIntervalSince1970: 1001))
        #expect(sightings.lastInCache("com.example.app\(capacity):Item-0") == Date(timeIntervalSince1970: TimeInterval(1000 + capacity)))
    }
}
