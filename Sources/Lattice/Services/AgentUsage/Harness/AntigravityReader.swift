// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation
import SQLite3

/// Reads Google Antigravity (`agy` CLI, Antigravity IDE, Antigravity 2.0, and
/// ACP hosts) `transcript.jsonl` files. Each `PLANNER_RESPONSE` carries token
/// counts, ISO-8601 timestamp, and optional model ID; `USER_INPUT` and step
/// status drive live turn detection.
struct AntigravityReader: AgentHarnessReader {
    var provider: AgentProvider { .antigravity }

    func parse(_ line: Data, state: inout AgentLogState, now: Date) -> [AgentLogEntry] {
        guard let object = AgentLogObject(line),
              let type = object.string("type", maxBytes: 64) else { return [] }

        let date = object.string("created_at", maxBytes: 64).flatMap(AgentTimestamp.parse) ?? now

        switch type {
        case "USER_INPUT":
            var entries: [AgentLogEntry] = []
            if state.turnOpen {
                entries.append(.turnEnded(date, completed: false, duration: nil))
            }
            state.turnOpen = true
            entries.append(.turnBegan(date))
            if !state.model.isEmpty || !state.project.isEmpty {
                entries.append(.turnContext(model: state.model, project: state.project))
            }
            return entries

        case "PLANNER_RESPONSE":
            let model = object.string("model", maxBytes: 128) ?? ""
            if !model.isEmpty { state.model = model }

            var entries: [AgentLogEntry] = []
            if !state.turnOpen {
                state.turnOpen = true
                entries.append(.turnBegan(date))
            } else {
                entries.append(.turnActive(date))
            }
            if !state.model.isEmpty || !state.project.isEmpty {
                entries.append(.turnContext(model: state.model, project: state.project))
            }

            let input = min(object.unsignedInteger("input_tokens") ?? 0, 1_000_000_000_000)
            let cacheRead = min(object.unsignedInteger("cache_read_tokens") ?? 0, 1_000_000_000_000)
            let output = min(object.unsignedInteger("output_tokens") ?? 0, 1_000_000_000_000)
            let tokens = AgentTokens(input: input, cacheWrite: 0, cacheRead: cacheRead, output: output)

            if tokens.total > 0 {
                let step = object.unsignedInteger("step_index").map(String.init)
                    ?? String(Int(date.timeIntervalSince1970 * 1000))
                let session = state.session.isEmpty ? "agy" : state.session
                let key = "antigravity:\(session):\(step)"
                let billable = AgentBillable(tokens: tokens)
                let (cost, savings) = AgentPricing.cost(billable, model: model, at: date)
                let record = AgentUsageRecord(provider: .antigravity, date: date, model: model,
                                              project: state.project, session: session,
                                              tokens: tokens, cost: cost, savings: savings)
                entries.append(.usage(key: key, record: record, billable: billable))
            }

            let status = object.string("status", maxBytes: 32) ?? ""
            if status == "DONE" {
                let hasToolCalls = Self.hasNonEmptyToolCalls(line)
                if hasToolCalls {
                    entries.append(.turnSettled(date))
                } else {
                    state.turnOpen = false
                    entries.append(.turnEnded(date, completed: true, duration: nil))
                }
            } else if status == "ERROR" {
                state.turnOpen = false
                entries.append(.turnEnded(date, completed: false, duration: nil))
            }
            return entries

        default:
            if state.turnOpen {
                return [.turnActive(date)]
            }
            return []
        }
    }

    /// Cheap byte check for a non-empty `"tool_calls":[...]` array without
    /// decoding potentially large tool payloads.
    private static func hasNonEmptyToolCalls(_ line: Data) -> Bool {
        let key = Data(#""tool_calls":"#.utf8)
        let spacedKey = Data(#""tool_calls": "#.utf8)
        let range = line.range(of: key) ?? line.range(of: spacedKey)
        guard let range else { return false }
        var idx = range.upperBound
        while idx < line.endIndex, line[idx] == 0x20 || line[idx] == 0x09 { idx += 1 }
        guard idx < line.endIndex, line[idx] == 0x5B else { return false } // '['
        idx += 1
        while idx < line.endIndex, line[idx] == 0x20 || line[idx] == 0x09 { idx += 1 }
        return idx < line.endIndex && line[idx] != 0x5D // not immediately ']'
    }

    /// Extracts the conversation ID from `<root>/<conversation-id>/.system_generated/logs/transcript.jsonl`.
    static func sessionID(for path: String) -> String {
        let url = URL(fileURLWithPath: path)
        // .../brain/<conversation-id>/.system_generated/logs/transcript.jsonl
        let logs = url.deletingLastPathComponent()
        let sysGen = logs.deletingLastPathComponent()
        let conv = sysGen.deletingLastPathComponent()
        let id = conv.lastPathComponent
        return id.isEmpty ? url.lastPathComponent : id
    }

    private static let cacheLock = NSLock()
    private static var cachedProjects: [String: [String: String]] = [:]
    private static var cachedAt: [String: Date] = [:]

    /// The conversation's workspace project, looked up in the
    /// `conversation_summaries.db` that sits beside the transcript's `brain`
    /// folder: `~/.gemini/antigravity` for the app and CLI, each T3 Code
    /// profile's own `antigravity-acp` folder for ACP hosts. Cached a minute.
    static func project(forTranscript path: String) -> String? {
        guard let range = path.range(of: "/brain/", options: .backwards) else { return nil }
        let database = String(path[..<range.lowerBound]) + "/conversation_summaries.db"
        let session = sessionID(for: path)
        return cacheLock.withLock {
            let now = Date()
            if now.timeIntervalSince(cachedAt[database] ?? .distantPast) > 60 {
                cachedProjects[database] = projectMap(database: database)
                cachedAt[database] = now
            }
            return cachedProjects[database]?[session]
        }
    }

    /// Best-effort read-only lookup of workspace project names.
    static func projectMap(database dbPath: String) -> [String: String] {
        guard FileManager.default.fileExists(atPath: dbPath) else { return [:] }
        if let map = projectMap(opening: dbPath, flags: SQLITE_OPEN_READONLY) { return map }
        // A WAL database that no one has open has no `-shm` file, and a
        // read-only open cannot create one, so it fails, as T3 Code's copy
        // usually does. Read as immutable it opens; with no `-wal` file that
        // is all of it, and otherwise only the newest rows wait for the
        // next checkpoint.
        guard var components = URLComponents(url: URL(fileURLWithPath: dbPath), resolvingAgainstBaseURL: false)
        else { return [:] }
        components.queryItems = [URLQueryItem(name: "mode", value: "ro"), URLQueryItem(name: "immutable", value: "1")]
        guard let uri = components.url?.absoluteString else { return [:] }
        return projectMap(opening: uri, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_URI) ?? [:]
    }

    /// Nil when the database could not be opened or read.
    private static func projectMap(opening path: String, flags: Int32) -> [String: String]? {
        var db: OpaquePointer?
        guard sqlite3_open_v2(path, &db, flags | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return nil
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 150)

        var statement: OpaquePointer?
        let sql = "SELECT conversation_id, workspace_uris FROM conversation_summaries WHERE workspace_uris != ''"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return nil }
        defer { sqlite3_finalize(statement) }

        var result: [String: String] = [:]
        var step = sqlite3_step(statement)
        while step == SQLITE_ROW {
            if let idC = sqlite3_column_text(statement, 0), let uriC = sqlite3_column_text(statement, 1),
               let name = projectName(from: String(cString: uriC)) {
                result[String(cString: idC)] = name
            }
            step = sqlite3_step(statement)
        }
        return step == SQLITE_DONE ? result : nil
    }

    /// Extracts the last path component from a `file://` workspace URI list.
    static func projectName(from workspaceURIs: String) -> String? {
        let candidates = workspaceURIs
            .replacingOccurrences(of: "[", with: "")
            .replacingOccurrences(of: "]", with: "")
            .replacingOccurrences(of: "\"", with: "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        for raw in candidates where !raw.isEmpty {
            let path: String
            if let url = URL(string: raw), url.isFileURL { path = url.path }
            else if raw.hasPrefix("/") { path = raw }
            else { continue }
            // Setup and probe runs in temporary folders are not projects.
            if path.hasPrefix("/private/var/folders/") || path.hasPrefix("/var/folders/") { continue }
            let name = AgentLogParser.projectName(path)
            if !name.isEmpty, name != "/" { return name }
        }
        return nil
    }
}
