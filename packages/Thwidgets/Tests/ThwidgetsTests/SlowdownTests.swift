//
//  SlowdownTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thwidgets

struct SlowdownTests {
    private let mail = RunningApp(pid: 7, name: "Mail", path: "/Applications/Mail.app")

    @Test func `a Mac that does fine has one line and nothing to do`() {
        let fine = Slowdown(.init(busy: 0.8, processor: .init(name: "Mail", use: 0.7, app: mail), memory: .init(name: "Mail", use: 8, app: mail), storage: .init(free: 5, total: 100)))
        #expect(fine.causes.isEmpty)
        #expect(fine.section.items == [CardMenuItem(line: Slowdown.nothing)])
    }

    @Test func `memory comes before the processor`() {
        let both = Slowdown(.init(busy: 0.9, processor: .init(name: "Mail", use: 0.6, app: mail), isMemoryLow: true, memory: .init(name: "Mail", use: 1_073_741_824, app: mail)))
        #expect(both.causes.map(\.text) == [
            "Memory is low. Mail uses the most: \(CardContent.size(1 << 30, style: .memory))",
            "The processor is busy. Mail uses the most: \(0.6.formatted(.percent.precision(.fractionLength(0))))",
        ])
        #expect(both.section.items.map(\.actionTitle) == ["Quit Mail", "Quit Mail"], "a card's menu asks for a second step")
    }

    @Test func `a program that isn't an app is named but can't be quit`() {
        let tool = Slowdown(.init(busy: 0.9, processor: .init(name: "swift-frontend", use: 0.5)))
        #expect(tool.causes.map(\.text).joined().contains("swift-frontend"))
        #expect(tool.section.items.allSatisfy { $0.action == nil && $0.actionTitle == nil })
    }

    @Test func `nobody is blamed for work the system doesn't tell about`() {
        let hidden = Slowdown(.init(busy: 0.95, processor: .init(name: "Mail", use: 0.05, app: mail)))
        #expect(!hidden.causes.map(\.text).joined().contains("Mail"))
        #expect(hidden.causes.count == 1 && hidden.causes[0].app == nil)
    }

    @Test(arguments: [CardCondition.hot, .veryHot])
    func `heat, a full disk and Low Power Mode are causes too`(heat: CardCondition) {
        let signs = Slowdown.Signs(condition: heat, storage: .init(free: 4, total: 100), isLowPowerMode: true)
        #expect(Slowdown(signs).causes.count == 3)
        #expect(Slowdown(.init(condition: .offline)).causes.isEmpty)
    }

    @Test func `use is added up by app, and by program outside of one`() throws {
        let processes = [
            AppUse.Process(pid: 7, path: "/Applications/Mail.app/Contents/MacOS/Mail", memory: 30),
            AppUse.Process(pid: 8, path: "/Applications/Mail.app/Contents/helper", memory: 30),
            AppUse.Process(pid: 9, path: "/usr/bin/tool", memory: 25),
            AppUse.Process(pid: 10, path: "/opt/tool", memory: 25),
        ]
        let app = try #require(AppUse.heaviest(processes, among: [mail]) { Double($0.memory) })
        #expect(app.name == "Mail" && app.app == mail && app.use == 60)
        let tool = try #require(AppUse.heaviest(processes, among: []) { $0.pid > 8 ? 25 : 0 })
        #expect(tool.name == "tool" && tool.app == nil && tool.use == 50)
        #expect(AppUse.heaviest([], among: [mail]) { _ in 1 } == nil)
    }

    @Test func `two apps with one name are counted apart`() throws {
        let copy = RunningApp(pid: 8, name: "Mail", path: "/Applications/Old/Mail.app")
        let processes = [AppUse.Process(pid: 7, path: "", memory: 1), AppUse.Process(pid: 8, path: "", memory: 60)]
        let most = try #require(AppUse.heaviest(processes, among: [mail, copy]) { Double($0.memory) })
        #expect(most.app == copy && most.use == 60)
    }

    @Test func `the pages of a browser aren't named after their process`() {
        let page = AppUse.Process(pid: 9, path: "/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent")
        #expect(AppUse.heaviest([page], among: [mail]) { _ in 1 }?.name == "Web pages")
    }

    @Test func `this Mac is judged by a real measure`() async throws {
        let measure = try #require(await ProcessorMeasure.take())
        let busy = try #require(measure.busy)
        #expect((0 ... 1).contains(busy))
        #expect(Slowdown.find(measure).causes.contains { $0.text.hasPrefix("The processor is busy") } == (busy > 0.8))
    }
}
