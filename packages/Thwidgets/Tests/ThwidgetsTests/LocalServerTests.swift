//
//  LocalServerTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Darwin
import Synchronization
import Testing
@testable import Thwidgets

struct LocalServerTests {
    private func process(_ pid: pid_t, _ name: String, _ path: String, parent: pid_t = 1, folder: String? = nil) -> LocalServer.Process {
        LocalServer.Process(pid: pid, parent: parent, started: .seconds(1), name: name, path: path, folder: folder)
    }

    @Test func `servers are named after their app or tool and the project they work in`() {
        let home = URL.homeDirectory.path
        let droppy = RunningApp(pid: 2, name: "Droppy", path: "/Applications/Droppy.app")
        let servers = LocalServer.servers([
            (process(5, "node", "/opt/homebrew/bin/node", folder: "\(home)/Projects/shop"), [5173, 3000]),
            (process(2, "Droppy", "/Applications/Droppy.app/Contents/MacOS/Droppy", folder: "/"), [46321]),
            (process(6, "python3", "/usr/local/bin/python3", folder: home), [8000]),
            (process(7, "helper", "/opt/helper", folder: "\(home)/Library/Containers/helper/Data"), [9000]),
        ], apps: [droppy])
        #expect(servers.map(\.title) == ["3000: node, shop", "5173: node, shop", "8000: python3", "9000: helper", "46321: Droppy"])
        #expect(servers.first?.address == "http://localhost:3000")
    }

    @Test func `workers count with the process that started them, and separate servers stay separate`() {
        let servers = LocalServer.servers([
            (process(10, "gunicorn", "/opt/gunicorn"), [8000]), (process(11, "gunicorn", "/opt/gunicorn", parent: 10), [8000, 8001]),
            (process(20, "node", "/opt/node"), [8000]),
        ], apps: [])
        #expect(servers.map { "\($0.port) \($0.process.pid)" } == ["8000 10", "8000 20", "8001 11"])
    }

    @Test(arguments: [
        ("/usr/libexec/rapportd", true), ("/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter", true), ("/usr/sbin/httpd", true),
        ("/usr/bin/ssh", false), ("/System/Library/Frameworks/Ruby.framework/Versions/2.6/usr/bin/ruby", false), ("/opt/homebrew/bin/node", false),
    ])
    func `the parts of macOS are left out, but not its tools`(path: String, isSystem: Bool) {
        #expect(LocalServer.isSystem(path) == isSystem)
        #expect(LocalServer.servers([(process(5, "it", path), [80])], apps: []).isEmpty == isSystem)
    }

    @Test func `the card counts them`() {
        let content = CardContent(.servers(ports: [3000, 5173]), after: nil)
        #expect(content.value == "2 servers" && content.detail == "3000, 5173" && content.needsAttention)
        #expect(BarContent(.ports, content).text == "2")
        let none = CardContent(.servers(ports: []), after: nil)
        #expect(none.value == "No servers" && !none.needsAttention)
        #expect(CardContent(.servers(ports: [80]), after: nil).value == "1 server")
        #expect(NSImage(systemSymbolName: Card.ports.symbol, accessibilityDescription: nil) != nil)
    }

    @Test func `each server can be opened, copied and stopped`() throws {
        let server = LocalServer(port: 3000, process: process(5, "node", "/opt/node"), name: "node")
        let item = try #require(LocalServer.section([server])?.items.first)
        #expect(item.choices.map(\.action) == [.open("http://localhost:3000"), .copy("http://localhost:3000"), .stop(server)])
        #expect(CardAction.stop(server).question?.title == "Stop node on port 3000?")
        #expect(item.choices.prefix(2).allSatisfy { $0.action?.question == nil })
        #expect(LocalServer.section([]) == nil)
        let own = LocalServer(port: 1, process: process(getpid(), "tests", "/opt/tests"), name: "tests")
        #expect(LocalServer.section([own])?.items.first?.choices.count == 2, "it doesn't stop itself")
    }

    /// Opens a port the system chooses, on this Mac only.
    private func listen() throws -> (socket: Int32, port: UInt16) {
        let socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        try #require(socket >= 0)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let result = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                bind(socket, address, size) == 0 && Darwin.listen(socket, 1) == 0 && getsockname(socket, address, &size) == 0
            }
        }
        try #require(result)
        return (socket, UInt16(bigEndian: address.sin_port))
    }

    @Test func `a port is found while it is open`() throws {
        let (socket, port) = try listen()
        let found = LocalServer.running().first { $0.port == port }
        let isCounted = LocalServer.openPorts().contains(port)
        close(socket)
        #expect(found?.process.pid == getpid() && isCounted)
        #expect(!LocalServer.running().contains { $0.port == port && $0.process.pid == getpid() })
    }

    @Test func `only the process that was shown is stopped`() async throws {
        let sleeper = Foundation.Process()
        sleeper.executableURL = URL(filePath: "/bin/sleep")
        sleeper.arguments = ["60"]
        try sleeper.run()
        defer { sleeper.terminate() }
        let shown = try #require(LocalServer.process(sleeper.processIdentifier))
        let earlier = LocalServer.Process(pid: shown.pid, parent: shown.parent, started: shown.started - .seconds(1), name: shown.name, path: shown.path)
        #expect(!LocalServer(port: 1, process: earlier, name: "sleep").stop())
        #expect(sleeper.isRunning)
        #expect(LocalServer(port: 1, process: shown, name: "sleep").stop())
        sleeper.waitUntilExit()
        #expect(sleeper.terminationReason == .uncaughtSignal && sleeper.terminationStatus == SIGTERM)
        #expect(!LocalServer(port: 1, process: shown, name: "sleep").stop())
    }

    @Test func `another user's process is not known`() {
        #expect(LocalServer.process(1) == nil)
    }
}

@MainActor
struct ServerMenuTests {
    /// Writes down what it is told to do.
    private final class Recorder: CardActions {
        private let server: LocalServer
        private let state = Mutex<[CardAction]>([])

        var performed: [CardAction] {
            state.withLock(\.self)
        }

        init(_ server: LocalServer) {
            self.server = server
        }

        func sections(for _: Card) async -> [CardMenuSection] {
            [LocalServer.section([server])].compactMap(\.self)
        }

        func slowdown() async -> Slowdown? {
            nil
        }

        func perform(_ action: CardAction) async -> Bool {
            state.withLock { $0.append(action) }
            return true
        }
    }

    @MainActor
    private final class Asker {
        var answer = false
        var questions: [String] = []
    }

    @Test func `stopping waits for a yes`() async throws {
        let process = LocalServer.Process(pid: 99999, parent: 1, started: .zero, name: "node", path: "/opt/node")
        let actions = Recorder(LocalServer(port: 3000, process: process, name: "node"))
        let asker = Asker()
        var done: [Card] = []
        let actionMenu = CardActionMenu(
            actions: actions,
            confirm: { question in
                asker.questions.append(question.title)
                return asker.answer
            },
            onDone: { done.append($0) }
        )
        let menu = NSMenu()
        actionMenu.prepare(menu, for: .ports)
        actionMenu.open()
        try await wait { menu.numberOfItems == 3 }
        let choices = try #require(menu.items[2].submenu).items
        #expect(choices.map(\.title) == ["Open in Browser", "Copy Address", "Stop…"])
        _ = choices[2].target?.perform(choices[2].action, with: choices[2])
        try await Task.sleep(for: .milliseconds(50))
        #expect(asker.questions == ["Stop node on port 3000?"])
        #expect(actions.performed.isEmpty)
        asker.answer = true
        _ = choices[2].target?.perform(choices[2].action, with: choices[2])
        try await wait { done == [.ports] }
        #expect(actions.performed.count == 1)
    }
}
