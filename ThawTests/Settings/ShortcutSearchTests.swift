//
//  ShortcutSearchTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw
import ThawUI

@MainActor
@Suite("Shortcuts page search")
struct ShortcutSearchTests {
    private static let zen = ShortcutKeys(modifiers: .option, keyNames: ["Z"])

    private func finds(_ query: String, names: [String] = ["Toggle Zen Mode"], keys: ShortcutKeys? = zen) -> Bool {
        ShortcutQuery(query).matches(names: names, keys: keys)
    }

    @Test("The filter field finds a shortcut by the words of its names, in any order and case")
    func findsByName() {
        #expect(finds("zen"))
        #expect(finds("MODE toggle"))
        #expect(finds("swap", names: ["Shortcut", "Swap shown and hidden items"]), "an item's app or bundle counts")
        #expect(!finds("zen swap"), "every word has to be found")
        #expect(finds("  "), "a query of spaces leaves every row")
    }

    @Test("The filter field finds a shortcut by its keys, in symbols or in words")
    func findsByKeys() {
        for query in ["⌥Z", "⌥ z", "z⌥", "option z", "Opt Z", "alt+z", "opt-z", "⌥", "option"] {
            #expect(finds(query, names: ["Unrelated"]), "\(query)")
        }
        for query in ["⌘Z", "option x", "opt z x", "z"] {
            #expect(!finds(query, names: ["Unrelated"]), "\(query)")
        }
        #expect(finds("⌥Z", names: ["Unrelated"], keys: ShortcutKeys(modifiers: [.control, .option], keyNames: ["Z"])), "more modifiers still match")
        #expect(!finds("⌃⌥Z", names: ["Unrelated"]), "a modifier the shortcut lacks doesn't")
        #expect(!finds("⌥Z", names: ["Unrelated"], keys: nil), "nor does a row with no shortcut")
        let space = ShortcutKeys(modifiers: [.command, .shift], keyNames: ["Leertaste", "space"])
        #expect(finds("cmd shift space", names: ["Unrelated"], keys: space))
        #expect(finds("⌘⇧ leertaste", names: ["Unrelated"], keys: space))
    }

    @Test("Shortcuts with the same keys each name the others, and ones without keys never clash")
    func duplicates() {
        let optionS = KeyCombination(key: .s, modifiers: .option)
        let shortcuts = [
            ShortcutDuplicates.Shortcut(id: 1, name: "A", combination: optionS),
            ShortcutDuplicates.Shortcut(id: 2, name: "B", combination: KeyCombination(key: .d, modifiers: .option)),
            ShortcutDuplicates.Shortcut(id: 3, name: "C", combination: optionS),
            ShortcutDuplicates.Shortcut(id: 4, name: "D", combination: nil),
            ShortcutDuplicates.Shortcut(id: 5, name: "E", combination: nil),
            ShortcutDuplicates.Shortcut(id: 6, name: "F", combination: optionS),
        ]
        #expect(ShortcutDuplicates.others(in: shortcuts) == [1: ["C", "F"], 3: ["A", "F"], 6: ["A", "C"]])
        #expect(ShortcutDuplicates.note(naming: ["Toggle Zen Mode"]).contains("Toggle Zen Mode"))
    }

    @Test("Every built-in row is the settings search result of the same name, and Simple Mode lists what its search finds")
    func rowsMatchSearch() throws {
        for tab in ShortcutsTab.allCases {
            let full = tab.actions(simpleMode: false, alwaysHiddenOn: true)
            let simple = tab.actions(simpleMode: true, alwaysHiddenOn: true)
            #expect(Set(simple).isSubset(of: Set(full)))
            for action in full {
                let row = try #require(action.settingsRow)
                let entry = try #require(SearchIndex.entry(withID: row.anchor), "\(row.anchor) is a search result")
                #expect(entry.pane == .hotkeys && entry.titleKey.key == row.title.key)
                #expect(SearchIndex.fullModeOnlyIDs.contains(row.anchor) != simple.contains(action), "\(row.anchor)")
            }
        }
        #expect(!ShortcutsTab.visibility.actions(simpleMode: false, alwaysHiddenOn: false).contains(.toggleAlwaysHiddenSection))
        #expect(ShortcutsTab.menuBarItems.listsItems(simpleMode: false) && !ShortcutsTab.menuBarItems.listsItems(simpleMode: true))
    }

    @Test("Filtering keeps the matching rows of every tab, grouped under their tabs in the page's order")
    func results() {
        let settings = HotkeysSettings()
        settings.hotkey(withAction: .toggleZenMode)?.keyCombination = KeyCombination(key: .z, modifiers: .option)
        settings.hotkey(withAction: .toggleLayoutEditor)?.keyCombination = KeyCombination(key: .l, modifiers: [.option, .shift])
        let rows = ShortcutRow.rows(
            on: ShortcutsTab.allCases,
            settings: settings,
            simpleMode: false,
            alwaysHiddenOn: true,
            items: [],
            profiles: [],
            profileHotkeys: [:]
        )
        let results = { (query: String, filter: ShortcutFilter) in
            ShortcutRow.results(rows, query: ShortcutQuery(query), filter: filter)
        }
        let ids = { (groups: [ShortcutGroup]) in groups.map { $0.rows.map(\.id) } }
        let assigned = results("", .assigned)
        #expect(assigned.map(\.tab) == [.visibility, .layout])
        #expect(ids(assigned) == [["action.ToggleZenMode"], ["action.ToggleLayoutEditor"]])
        #expect(ids(results("⌥", .all)) == ids(assigned))
        #expect(ids(results("layout", .unassigned)) == [["action.ToggleLayoutWindow"]])
        #expect(results("nothing like this", .all).isEmpty)
    }
}
