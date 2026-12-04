// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation

/// Reads Antigravity's plan limits the way its own `/usage` command shows
/// them, through the `agy` CLI in print mode. The command is answered by the
/// CLI from the account without running a turn: no prompt reaches a model,
/// no tokens are spent and no conversation is saved. Antigravity signs in by
/// itself; Lattice never sees its credentials.
enum AgentAntigravityServer {
    static let timeout: TimeInterval = 25
    /// While the AI page is on screen a reading this old is asked again.
    static let freshness: TimeInterval = 60
    /// Otherwise the CLI starts at most this often.
    static let backgroundFreshness: TimeInterval = 5 * 60
    /// After a check without an answer.
    static let retryAfter: TimeInterval = 15 * 60
    static let arguments = ["-p", "/usage", "--output-format", "json", "--print-timeout", "20s"]

    static func interval(failed: Bool, pageVisible: Bool) -> TimeInterval {
        failed ? retryAfter : pageVisible ? freshness : backgroundFreshness
    }

    /// Where its installer, Homebrew and the app's PATH put `agy`.
    static func candidates(home: URL, searchPath: String? = nil) -> [URL] {
        var folders = [home.appending(path: ".local/bin").path, "/opt/homebrew/bin", "/usr/local/bin"]
        folders += (searchPath ?? "").split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
        return folders.map { URL(fileURLWithPath: $0, isDirectory: true).appending(path: "agy") }
    }

    static func executable(home: URL, searchPath: String? = nil) -> URL? {
        candidates(home: home, searchPath: searchPath).first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    enum CheckResult: Equatable {
        case reading(AgentLimits)
        case empty
        case failed

        var limits: AgentLimits? {
            if case .reading(let limits) = self { return limits }
            return nil
        }
    }

    /// Runs `/usage` once; `.failed` when the CLI is missing, signed out, slow
    /// or answers with something else, and `.empty` when the CLI succeeded but
    /// every quota group is unused. Call off the main thread.
    static func check(home: URL, searchPath: String?, now: () -> Date = Date.init) -> CheckResult {
        guard let executable = executable(home: home, searchPath: searchPath) else { return .failed }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        // Its home, so no project folder is opened for the check.
        process.currentDirectoryURL = home
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = ([executable.deletingLastPathComponent().path, "/usr/bin", "/bin"]
            + (searchPath.map { [$0] } ?? [])).joined(separator: ":")
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do { try process.run() } catch { return .failed }
        let deadline = DispatchTime.now() + timeout
        let finished = DispatchSemaphore(value: 0)
        let read = OutputBox()
        let handle = output.fileHandleForReading
        DispatchQueue.global(qos: .utility).async {
            read.data = handle.readDataToEndOfFile()
            finished.signal()
        }
        func abort() -> CheckResult {
            process.terminate()
            if exited.wait(timeout: .now() + 1) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 1)
            }
            return .failed
        }
        if finished.wait(timeout: deadline) == .timedOut {
            return abort()
        }
        if exited.wait(timeout: deadline) == .timedOut {
            return abort()
        }
        guard process.terminationStatus == 0 else { return .failed }
        return limits(from: read.data, observed: now())
    }

    /// Written by the reading thread before the semaphore it waits on.
    private final class OutputBox: @unchecked Sendable { var data = Data() }

    /// The groups' weekly and 5-hour buckets. A group never used, every
    /// bucket full with no renewal, is left out so its card shows only
    /// what is being spent.
    static func limits(from data: Data, observed: Date) -> CheckResult {
        guard data.count <= 1 << 20,
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              json["status"] as? String == "SUCCESS",
              let command = json["command"] as? [String: Any], command["name"] as? String == "usage",
              let groups = (command["data"] as? [String: Any])?["groups"] as? [[String: Any]] else { return .failed }
        var windows: [AgentLimitWindow] = []
        var rejectedBuckets = 0
        for group in groups {
            let name = (group["name"] as? String).map(scopeName)
            let buckets = (group["buckets"] as? [[String: Any]]) ?? []
            var parsed: [AgentLimitWindow] = []
            for bucket in buckets {
                guard let id = bucket["id"] as? String, id.utf8.count <= 64,
                      let fraction = bucket["remaining_fraction"] as? NSNumber,
                      CFGetTypeID(fraction) != CFBooleanGetTypeID(), fraction.doubleValue.isFinite else {
                    rejectedBuckets += 1
                    continue
                }
                let window = bucket["window"] as? String
                let kind: AgentLimitWindow.Kind = window == "weekly" ? .weekly : window == "5h" ? .session : .other
                let minutes = window == "weekly" ? 10_080 : window == "5h" ? 300 : nil
                // The epoch stands for "no renewal yet".
                let resets = (bucket["reset_time"] as? String).flatMap(AgentTimestamp.parse)
                    .flatMap { $0.timeIntervalSince1970 > 86_400 ? $0 : nil }
                let used = min(100, max(0, (1 - fraction.doubleValue) * 100))
                parsed.append(AgentLimitWindow(id: "antigravity.\(id)", kind: kind, minutes: minutes, scope: name,
                                               usedPercent: used, resetsAt: resets.flatMap { $0 > observed ? $0 : nil }))
            }
            let unused = parsed.allSatisfy { $0.usedPercent == 0 && $0.resetsAt == nil }
            if !unused { windows += parsed }
        }
        if windows.isEmpty {
            return rejectedBuckets > 0 ? .failed : .empty
        }
        return .reading(AgentLimits(provider: .antigravity, windows: windows, observedAt: observed, source: .account))
    }

    /// "Gemini Models" reads "Gemini" on a card that already says limits.
    static func scopeName(_ group: String) -> String {
        let trimmed = group.trimmingCharacters(in: .whitespaces)
        for suffix in [" Models", " models"] where trimmed.hasSuffix(suffix) {
            return String(trimmed.dropLast(suffix.count))
        }
        return trimmed
    }
}
