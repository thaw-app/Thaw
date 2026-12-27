//
//  AXGeometryCatalogTests+Identity.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Testing
import ThawAXCore
@testable import ThawAXProvider

extension AXGeometryCatalogTests {
    /// Live on 2026-10-09. A Live Activity reports a container a point larger than itself among its
    /// descendants. The container covers the whole crop, so it overlapped it by exactly as much as
    /// the item's own frame did. That was read as a tie, the item got no live frame, and its picture
    /// was never taken.
    @Test("An item whose descendant frame encloses it still resolves to its own frame")
    func enclosingDescendantDoesNotTieWithTheItem() {
        let pill = "live-activity-pill-com.apple.chrono.WidgetRenderer-Activities"
        let own = CGRect(x: 1338.9, y: 3, width: 109.6, height: 24)
        let frames = [
            own,
            CGRect(x: 1391.05, y: 0, width: 60.5, height: 30),
            CGRect(x: 1391, y: 0, width: 61, height: 30),
            CGRect(x: 1391.5, y: 8, width: 57.3, height: 14.3),
            CGRect(x: 1337.9, y: 1.5, width: 111.1, height: 27),
        ]
        #expect(AXGeometryCatalog.frame(overlapping: own, in: frames) == own)
        #expect(AXGeometryCatalog.frame(overlapping: own, in: frames.reversed()) == own)

        var snapshot = frames.map { AXGeometryCatalog.Entry(ownerPID: 907, itemIndex: 0, identityTitle: pill, frame: $0) }
        snapshot.append(AXGeometryCatalog.Entry(
            ownerPID: 907,
            itemIndex: 1,
            identityTitle: "com.apple.menuextra.audiovideo",
            frame: CGRect(x: 1470, y: 0, width: 20, height: 30)
        ))
        #expect(AXGeometryCatalog.match(ownerPID: 907, identityTitle: pill, bounds: own, in: snapshot) == .frame(own))
    }

    @Test("Two different frames that fit the crop equally well are still a tie")
    func equallyFittingFramesStayAmbiguous() {
        let crop = CGRect(x: 100, y: 0, width: 24, height: 24)
        let left = CGRect(x: 94, y: 0, width: 24, height: 24)
        let right = CGRect(x: 106, y: 0, width: 24, height: 24)
        #expect(AXGeometryCatalog.frame(overlapping: crop, in: [left, right]) == nil)
    }

    @Test("Legacy identity resolution leaves Siri and other anonymous hosts alone")
    func legacyIdentityIsScoped() {
        #expect(AXGeometryCatalog.identityTitle(
            namespace: .systemUIServer, attributes: .init(title: "Siri"), descendants: []
        ) == "Siri")
        #expect(AXGeometryCatalog.identityTitle(
            namespace: .menuBarAgent, attributes: .init(), descendants: []
        ) == nil)
    }

    @Test("Whitespace-only labels resolve to the inventory's identity")
    func whitespaceLabelsMatchInventory() {
        let namespace = MenuBarItemTag.Namespace.string("com.example.app")
        let catalog = AXGeometryCatalog.identityTitle(
            namespace: namespace,
            attributes: .init(identifier: " ", title: "\t", accessibilityDescription: " \n"),
            descendants: [.init(identifier: "_NS:12"), .init(accessibilityDescription: "Battery")]
        )
        let inventory = MenuBarItemAXProvider.rawItem(
            namespace: namespace,
            labels: AXItemLabels(
                identifier: " ",
                childIdentifier: "_NS:12",
                accessibilityDescription: " \n",
                childDescription: "Battery",
                axTitle: "\t"
            ),
            fallbackIndex: 0,
            bounds: .zero,
            ownerPID: 1
        ).identityTitle
        #expect(catalog == inventory)
        #expect(catalog == MenuBarItemAXProvider.identityTitle(
            namespace: namespace, identifier: nil, accessibilityDescription: "Battery", displayTitle: "Battery"
        ))
    }

    @Test("A neighbour cannot validate another process's stale crop")
    func crossOwnerReplacementIsRejected() {
        let rect = CGRect(x: 851, y: 4.5, width: 24, height: 24)
        let snapshot = [AXGeometryCatalog.Entry(ownerPID: 2, itemIndex: 0, identityTitle: "Item-0", frame: rect)]
        #expect(AXGeometryCatalog.match(ownerPID: 1, identityTitle: "Item-0", bounds: rect, in: snapshot) == .ambiguous)
    }

    @Test("Collapsed Thaw controls do not claim a neighbouring glyph", arguments: [
        "Thaw.ControlItem.Hidden", "Thaw.ControlItem.AlwaysHidden", "Thaw.ControlItem.Visible",
    ])
    func collapsedDividerDoesNotInvalidateCrop(title: String) {
        // Droppy's live crop overlapped the 2-point divider by 1.5 points.
        let rect = CGRect(x: 1582, y: 3, width: 32, height: 24)
        let snapshot = [
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 0, identityTitle: "DroppyMenuBar", frame: rect),
            AXGeometryCatalog.Entry(
                ownerPID: ProcessInfo.processInfo.processIdentifier,
                itemIndex: 1,
                identityTitle: title,
                frame: CGRect(x: 1581.5, y: 3, width: 2, height: 24)
            ),
        ]
        #expect(AXGeometryCatalog.match(ownerPID: 1, identityTitle: "DroppyMenuBar", bounds: rect, in: snapshot) == .frame(rect))
    }

    @Test("Visible dividers and other processes still block overlapping crops", arguments: [
        ("Thaw.ControlItem.Hidden", CGFloat(3), true),
        ("Thaw.ControlItem.AlwaysHidden", CGFloat(16), true),
        ("Thaw.ControlItem.Visible", CGFloat(21), true),
        ("Thaw.ControlItem.Hidden", CGFloat(2), false),
        ("Item-0", CGFloat(2), true),
    ])
    func renderingOrForeignRootsRemainAmbiguous(title: String, width: CGFloat, isThaw: Bool) {
        let rect = CGRect(x: 1582, y: 3, width: 32, height: 24)
        let snapshot = [
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 0, identityTitle: "DroppyMenuBar", frame: rect),
            AXGeometryCatalog.Entry(
                ownerPID: isThaw ? ProcessInfo.processInfo.processIdentifier : 2,
                itemIndex: 1,
                identityTitle: title,
                frame: CGRect(x: 1581.5, y: 3, width: width, height: 24)
            ),
        ]
        #expect(AXGeometryCatalog.match(ownerPID: 1, identityTitle: "DroppyMenuBar", bounds: rect, in: snapshot) == .ambiguous)
    }

    @Test("Items sharing a name are told apart by the one sitting exactly at the bounds")
    func sharedNameResolvesByFrame() {
        let first = CGRect(x: 1443, y: 3, width: 65.5, height: 24)
        let second = CGRect(x: 1520, y: 3, width: 65.5, height: 24)
        let pill = "live-activity-pill"
        let snapshot = [
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 0, identityTitle: pill, frame: first),
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 0, identityTitle: pill, frame: CGRect(x: 1446, y: 3, width: 28.5, height: 24)),
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 1, identityTitle: pill, frame: second),
        ]
        #expect(AXGeometryCatalog.match(ownerPID: 1, identityTitle: pill, bounds: first, in: snapshot) == .frame(first))
        #expect(AXGeometryCatalog.match(ownerPID: 1, identityTitle: pill, bounds: second, in: snapshot) == .frame(second))
    }

    @Test("Items sharing a name stay ambiguous when neither, or both, sit at the bounds")
    func sharedNameWithoutOneFrameIsAmbiguous() {
        let rect = CGRect(x: 1443, y: 3, width: 65, height: 24)
        let elsewhere = CGRect(x: 1520, y: 3, width: 65, height: 24)
        let both = [
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 0, identityTitle: "Pill", frame: rect),
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 1, identityTitle: "Pill", frame: rect),
        ]
        #expect(AXGeometryCatalog.match(ownerPID: 1, identityTitle: "Pill", bounds: rect, in: both) == .ambiguous)
        let neither = [
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 0, identityTitle: "Pill", frame: elsewhere),
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 1, identityTitle: "Pill", frame: CGRect(x: 1600, y: 3, width: 65, height: 24)),
        ]
        #expect(AXGeometryCatalog.match(ownerPID: 1, identityTitle: "Pill", bounds: rect, in: neither) == .ambiguous)
    }

    @Test("Separate anonymous items sharing a frame remain ambiguous")
    func sameOwnerAnonymousItemsAreNotDescendants() {
        let rect = CGRect(x: 862, y: 4.5, width: 33, height: 24)
        let snapshot = [
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 0, identityTitle: nil, frame: rect),
            AXGeometryCatalog.Entry(ownerPID: 1, itemIndex: 1, identityTitle: nil, frame: rect),
        ]
        #expect(AXGeometryCatalog.match(ownerPID: 1, identityTitle: "Item#", bounds: rect, in: snapshot) == .ambiguous)
    }
}
