//
//  ControlItemRowAgreementTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import MenuBarModel
import Testing
@testable import Thaw

struct ControlItemRowAgreementTests {
    private let owners = ["com.stonerl.Thaw", "Thaw"]

    private func key(_ owner: String, _ item: ControlItemIdentifier) -> String {
        "status:\(owner)::\(item.rawValue)"
    }

    @Test
    func theOtherSpellingTakesTheChosenWeight() {
        let positions = [
            key("Thaw", .hidden): 910, key("com.stonerl.Thaw", .hidden): 583,
            key("Thaw", .alwaysHidden): 1144, key("com.stonerl.Thaw", .alwaysHidden): 584,
        ]
        let writes = ControlItemRowAgreement.writes(
            in: positions,
            owners: owners,
            chosenKeys: [.hidden: key("Thaw", .hidden), .alwaysHidden: key("Thaw", .alwaysHidden)]
        )
        #expect(writes == [key("com.stonerl.Thaw", .hidden): 910, key("com.stonerl.Thaw", .alwaysHidden): 1144])
    }

    @Test
    func agreeingRowsNeedNoWrite() {
        let positions = [key("Thaw", .hidden): 910, key("com.stonerl.Thaw", .hidden): 910]
        let writes = ControlItemRowAgreement.writes(
            in: positions, owners: owners, chosenKeys: [.hidden: key("Thaw", .hidden)]
        )
        #expect(writes.isEmpty)
    }

    @Test
    func missingSpellingsAreNotAdded() {
        let positions = [key("com.stonerl.Thaw", .visible): 562]
        let writes = ControlItemRowAgreement.writes(
            in: positions, owners: owners, chosenKeys: [.visible: key("com.stonerl.Thaw", .visible)]
        )
        #expect(writes.isEmpty)
    }

    @Test
    func aControlItemWithNoChosenRowIsLeftAlone() {
        let positions = [key("Thaw", .hidden): 910, key("com.stonerl.Thaw", .hidden): 583]
        let writes = ControlItemRowAgreement.writes(in: positions, owners: owners, chosenKeys: [:])
        #expect(writes.isEmpty)
    }

    @Test
    func theRowThatAgreesWithTheBarIsChosen() {
        // Ascending: the item sits at x 1104; a visible item at x 900 carries 700. 910 puts that item
        // on the lighter, left side as the bar shows it; 583 would put it on the right.
        let chosen = ControlItemRowAgreement.sortedRow(
            among: [(key: "a", weight: 583), (key: "b", weight: 910)],
            itemX: 1104,
            members: [(x: 900, weight: 700), (x: 1200, weight: 1034)],
            ascending: true,
            fallback: "a"
        )
        #expect(chosen == "b")
    }

    @Test
    func aTieGoesToTheFallbackWhenItIsTied() {
        // Both rows put the item between the two members, as the bar shows it. The fallback is the
        // second row, so taking the first of the tied rows would not pass.
        let chosen = ControlItemRowAgreement.sortedRow(
            among: [(key: "a", weight: 583), (key: "b", weight: 910)],
            itemX: 1104,
            members: [(x: 500, weight: 400), (x: 1200, weight: 1034)],
            ascending: true,
            fallback: "b"
        )
        #expect(chosen == "b")
    }

    @Test
    func aSingleRowNeedsNoEvidence() {
        let chosen = ControlItemRowAgreement.sortedRow(among: [(key: "only", weight: 1)], itemX: 0, members: [], ascending: true, fallback: nil)
        #expect(chosen == "only")
    }
}
