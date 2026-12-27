//
//  LocalServer.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Darwin
import Foundation

/// An app or a tool of this user that waits for connections on a TCP port.
struct LocalServer: Equatable {
    /// The process, with the moment it started, as its number may be another's by the time it is used.
    struct Process: Equatable {
        let pid: pid_t
        let parent: pid_t
        let started: Duration
        let name: String
        let path: String
        /// Where it works. Nil when the system doesn't tell.
        var folder: String?
    }

    let port: UInt16
    let process: Process
    let name: String

    var address: String {
        "http://localhost:\(port)"
    }

    var title: String {
        "\(port): \([name, project].compactMap(\.self).joined(separator: ", "))"
    }

    /// The folder's name, where it says something: apps start in the root, tools of the system in the home folder.
    private var project: String? {
        guard let folder = process.folder else { return nil }
        let url = URL(filePath: folder, directoryHint: .isDirectory).standardizedFileURL
        let isTelling = url.path != "/" && url.path != URL.homeDirectory.standardizedFileURL.path && !url.pathComponents.contains("Library")
        return isTelling ? url.lastPathComponent : nil
    }
}

extension LocalServer {
    /// A server that answers on two addresses, or with several processes of its own, counts once.
    static func servers(_ listeners: [(process: Process, ports: Set<UInt16>)], apps: [RunningApp]) -> [LocalServer] {
        let own = listeners.filter { !isSystem($0.process.path) }
        let ports = Dictionary(own.map { ($0.process.pid, $0.ports) }) { $0.union($1) }
        let names = AppUse.appNames(of: own.map { ($0.process.pid, $0.process.path) }, among: apps)
        return zip(own, names).flatMap { listener, app in
            listener.ports
                .filter { ports[listener.process.parent]?.contains($0) != true }
                .map { LocalServer(port: $0, process: listener.process, name: app ?? listener.process.name) }
        }
        .sorted { ($0.port, $0.process.pid) < ($1.port, $1.process.pid) }
    }

    /// The parts of macOS, but not the tools it brings along for people to run, such as ruby or ssh.
    static func isSystem(_ path: String) -> Bool {
        guard !path.contains("/usr/bin/") else { return false }
        return ["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/", "/Library/Apple/"].contains { path.hasPrefix($0) }
    }

    static func section(_ servers: [LocalServer]) -> CardMenuSection? {
        guard !servers.isEmpty else { return nil }
        return CardMenuSection(title: "Local servers", items: servers.map { server in
            var choices = [
                CardMenuItem(title: "Open in Browser", action: .open(server.address)),
                CardMenuItem(title: "Copy Address", action: .copy(server.address)),
            ]
            if server.process.pid != getpid() {
                choices.append(CardMenuItem(title: "Stop…", action: .stop(server)))
            }
            return CardMenuItem(title: server.title, choices: choices, action: nil)
        })
    }
}

extension LocalServer {
    static func running() -> [LocalServer] {
        let listeners = listeners()
        return listeners.isEmpty ? [] : servers(listeners.map { listener in
            var process = listener.process
            process.folder = folder(of: process.pid)
            return (process, listener.ports)
        }, apps: RunningApp.recognizable())
    }

    /// For the count alone, as finding out what the apps are called takes several times as long as finding the ports.
    static func openPorts() -> [UInt16] {
        servers(listeners(), apps: []).map(\.port)
    }

    private static func listeners() -> [(process: Process, ports: Set<UInt16>)] {
        AppUse.pids().compactMap { pid in
            let ports = ports(of: pid)
            return ports.isEmpty ? nil : process(pid).map { ($0, ports) }
        }
    }

    /// Asks the process to end, which it may refuse. Never more than that, and only if it is still the one that was shown.
    func stop() -> Bool {
        guard process.pid > 1, process.pid != getpid(), !Self.isSystem(process.path),
              let current = Self.process(process.pid), current.started == process.started, current.path == process.path
        else { return false }
        return kill(process.pid, SIGTERM) == 0
    }

    /// Nil for a process of another user, or one that runs with another's rights.
    static func process(_ pid: pid_t) -> Process? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
              info.pbi_uid == getuid(), info.pbi_ruid == getuid(), let path = AppUse.path(of: pid)
        else { return nil }
        let name = text(info.pbi_name)
        return Process(
            pid: pid,
            parent: pid_t(info.pbi_ppid),
            started: .seconds(info.pbi_start_tvsec) + .microseconds(info.pbi_start_tvusec),
            name: name.isEmpty ? URL(filePath: path).lastPathComponent : name,
            path: path
        )
    }

    private static func folder(of pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let folder = text(info.pvi_cdir.vip_path)
        return folder.isEmpty ? nil : folder
    }

    private static func ports(of pid: pid_t) -> Set<UInt16> {
        let stride = MemoryLayout<proc_fdinfo>.stride
        let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return [] }
        return withUnsafeTemporaryAllocation(of: proc_fdinfo.self, capacity: Int(size) / stride) { files in
            let used = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, files.baseAddress, Int32(files.count * stride))
            return Set(files.prefix(max(0, Int(used)) / stride).compactMap { file in
                file.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) ? listeningPort(pid, file.proc_fd) : nil
            })
        }
    }

    private static func listeningPort(_ pid: pid_t, _ file: Int32) -> UInt16? {
        var info = socket_fdinfo()
        let size = Int32(MemoryLayout<socket_fdinfo>.size)
        guard proc_pidfdinfo(pid, file, PROC_PIDFDSOCKETINFO, &info, size) == size,
              info.psi.soi_kind == Int32(SOCKINFO_TCP), info.psi.soi_proto.pri_tcp.tcpsi_state == Int32(TSI_S_LISTEN)
        else { return nil }
        // The kernel keeps the port in the network's byte order.
        return UInt16(bigEndian: UInt16(truncatingIfNeeded: info.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport))
    }

    private static func text(_ characters: some Any) -> String {
        withUnsafeBytes(of: characters) { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) ?? "" }
    }
}
