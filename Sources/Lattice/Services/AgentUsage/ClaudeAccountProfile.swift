// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Darwin
import Foundation

/// A Claude Code configuration directory, already set up by its owner.
/// An empty path keeps Claude's usual login: explicitly setting its default
/// directory would select a different Keychain entry and .claude.json file.
struct ClaudeAccountProfile: Equatable, Identifiable {
    var directory = ""
    /// Set only by `resolved(home:)`: the account file in `~/.claude` is read,
    /// but it holds the usual login, not a separate account.
    private(set) var standsForDefault = false
    var id: String { directory }
    var isDefault: Bool { directory.isEmpty }
    /// The usual login, whichever of its two account files it is read from. Its
    /// logs can also be in `~/.config/claude`, and the Claude app can stand in
    /// for its limits. An account chosen apart from it uses neither.
    var isUsualLogin: Bool { isDefault || standsForDefault }

    init(directory: String = "") {
        self.directory = directory
    }

    struct Identity: Equatable {
        let account: String?
        let email: String?
        let organization: String?

        /// One person can sign in to several organizations, each with its own
        /// plan and limits, so the organizations must match when both are known.
        func representsSameAccount(as other: Self) -> Bool {
            if let lhs = organization, let rhs = other.organization, lhs != rhs { return false }
            if let lhs = account, let rhs = other.account { return lhs == rhs }
            if let lhs = email?.lowercased(), let rhs = other.email?.lowercased() { return lhs == rhs }
            return false
        }
    }

    struct Reading {
        var identity: Identity?
        var plan: AgentPlan?
        var usageFetched: Date?
        /// The saved copy's percentages and renewals, to tell an answer Claude
        /// Code just fetched from one it repeated from that copy.
        var usageSignature: String?
    }

    static func selected(in defaults: UserDefaults = .standard) -> Self {
        Self(directory: defaults.string(forKey: DefaultsKey.notchAgentsClaudeProfile) ?? "")
    }

    func configurationURL(home: URL) -> URL {
        isDefault ? home.appending(path: ".claude", directoryHint: .isDirectory)
            : URL(fileURLWithPath: directory, isDirectory: true)
    }

    func profileURL(home: URL) -> URL {
        (isDefault ? home : configurationURL(home: home)).appending(path: ".claude.json")
    }

    /// Never silently fall back to the default account if a chosen folder
    /// disappears. Only metadata is inspected; credentials belong to Claude.
    func isAvailable(home: URL) -> Bool {
        guard !isDefault else { return true }
        guard directory.hasPrefix("/"), directory.utf8.count <= 4_096 else { return false }
        let folder = configurationURL(home: home)
        guard folder.path != "/", folder.resolvingSymlinksInPath() != home.resolvingSymlinksInPath(),
              let metadata = try? FileManager.default.attributesOfItem(atPath: folder.path),
              metadata[.type] as? FileAttributeType == .typeDirectory,
              (metadata[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
              let permissions = metadata[.posixPermissions] as? NSNumber, permissions.intValue & 0o022 == 0,
              let profile = try? FileManager.default.attributesOfItem(atPath: profileURL(home: home).path),
              profile[.type] as? FileAttributeType == .typeRegular,
              (profile[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
              (profile[.referenceCount] as? NSNumber)?.intValue == 1 else { return false }
        return true
    }

    func logURLs(home: URL) -> [URL] {
        guard isAvailable(home: home) else { return [] }
        let folders = isUsualLogin ? [home.appending(path: ".claude"), home.appending(path: ".config/claude")]
            : [configurationURL(home: home)]
        return folders.map { $0.appending(path: "projects", directoryHint: .isDirectory) }
    }

    /// Only account metadata and the usage timestamp survive decoding, in
    /// memory. No email, account identifier or token enters the usage archive.
    func read(home: URL) -> Reading {
        guard isAvailable(home: home),
              let size = try? profileURL(home: home).resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= 4 << 20,
              let data = try? Data(contentsOf: profileURL(home: home)), data.count <= 4 << 20,
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return Reading() }
        let account = json["oauthAccount"] as? [String: Any]
        let identity = account.map {
            Identity(account: Self.text($0["accountUuid"]), email: Self.text($0["emailAddress"]),
                     organization: Self.text($0["organizationUuid"]))
        }
        let plan = account.flatMap {
            AgentPlans.claude(organizationType: $0["organizationType"] as? String,
                             rateLimitTier: $0["organizationRateLimitTier"] as? String ?? $0["userRateLimitTier"] as? String)
        }
        let cached = json["cachedUsageUtilization"] as? [String: Any]
        let fetched = cached?["fetchedAtMs"] as? NSNumber
        let signature = (cached?["utilization"] as? [String: Any]).flatMap(AgentClaudeServer.signature)
        let date = fetched.flatMap { value -> Date? in
            guard CFGetTypeID(value) != CFBooleanGetTypeID(), value.doubleValue.isFinite, value.doubleValue > 0 else { return nil }
            return Date(timeIntervalSince1970: value.doubleValue / 1_000)
        }
        return Reading(identity: identity, plan: plan, usageFetched: date, usageSignature: signature)
    }

    func name(defaultName: String) -> String {
        guard !isDefault else { return defaultName }
        let name = URL(fileURLWithPath: directory).lastPathComponent
        return String((name.hasPrefix(".claude-") ? String(name.dropFirst(8)) : name).prefix(80))
    }

    func isHomeDefaultDirectory(home: URL) -> Bool {
        guard !isDefault else { return false }
        return configurationURL(home: home).resolvingSymlinksInPath().standardizedFileURL
            == home.appending(path: ".claude", directoryHint: .isDirectory).resolvingSymlinksInPath().standardizedFileURL
    }

    /// Resolves the default `~/.claude` profile to the active account file when
    /// `~/.claude.json` and `~/.claude/.claude.json` refer to the same login
    /// (or only `~/.claude/.claude.json` is signed in, as with `CLAUDE_CONFIG_DIR=~/.claude`).
    func resolved(home: URL) -> Self {
        guard isDefault || isHomeDefaultDirectory(home: home) else { return self }
        let defaultProfile = Self()
        let explicitProfile = isDefault
            ? Self(directory: home.appending(path: ".claude", directoryHint: .isDirectory).path)
            : self
        guard explicitProfile.isAvailable(home: home) else { return isDefault ? defaultProfile : self }
        guard var preferred = Self.preferredDefault(defaultProfile: defaultProfile, explicitProfile: explicitProfile,
                                                    home: home) else { return Self(directory: directory) }
        preferred.standsForDefault = !preferred.isDefault
        return preferred
    }

    /// When each of the usual login's two account files last changed.
    static func accountFileDates(home: URL) -> [Date?] {
        [home.appending(path: ".claude.json"), home.appending(path: ".claude/.claude.json")].map {
            (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        }
    }

    /// Every profile to offer. The active one is always among them, even once
    /// its folder no longer works, so its row can say so.
    static func listed(active: Self, home: URL) -> [Self] {
        let profiles = deduplicate([Self(), active] + discover(home: home), home: home)
        return profiles.contains { $0.id == active.id } ? profiles : profiles + [active]
    }

    /// The profile a folder picked by hand stands for, or nil when it holds no
    /// account. `~/.claude` keeps its login beside it in `~/.claude.json`, so
    /// without an account file of its own it is the usual login. One that has
    /// a file which cannot be used is refused, like any other folder.
    static func chosen(_ folder: URL, home: URL) -> Self? {
        let profile = Self(directory: folder.path)
        guard profile.isHomeDefaultDirectory(home: home) else { return profile.isAvailable(home: home) ? profile : nil }
        let file = profile.profileURL(home: home).path
        // Unlike `fileExists`, this also finds a link that leads nowhere.
        guard (try? FileManager.default.attributesOfItem(atPath: file)) != nil else { return Self() }
        let resolved = profile.resolved(home: home)
        return resolved.isAvailable(home: home) ? resolved : nil
    }

    /// Common profile locations only; arbitrary folders are chosen explicitly.
    static func discover(home: URL) -> [Self] {
        // URL enumeration can resolve a symlink in the home path. Preserve
        // its spelling: Claude keys its sign-in to the config directory.
        let names = (try? FileManager.default.contentsOfDirectory(atPath: home.path)) ?? []
        let candidates = names.filter { $0 == ".claude" || $0.hasPrefix(".claude-") }
            .map { home.appending(path: $0, directoryHint: .isDirectory) }
            + [home.appending(path: ".config/claude")]
        return candidates.sorted { $0.path < $1.path }.prefix(32).map { Self(directory: $0.path) }
            .filter { $0.isAvailable(home: home) }
    }

    /// Deduplicates candidate profiles by profile ID and resolved account file
    /// (`profileURL(home:)`), and collapses default (`~/.claude.json`) with
    /// explicit `~/.claude` (`~/.claude/.claude.json`) unless both files hold
    /// distinct signed-in accounts.
    static func deduplicate(_ profiles: [Self], home: URL) -> [Self] {
        var seenIDs = Set<String>()
        var seenFiles = Set<String>()
        var unique = profiles.filter { profile in
            guard seenIDs.insert(profile.id).inserted else { return false }
            let file = profile.profileURL(home: home).resolvingSymlinksInPath().standardizedFileURL.path
            return seenFiles.insert(file).inserted
        }
        guard let defaultIndex = unique.firstIndex(where: { $0.isDefault }),
              let explicitIndex = unique.firstIndex(where: { $0.isHomeDefaultDirectory(home: home) }),
              let winner = preferredDefault(defaultProfile: unique[defaultIndex],
                                            explicitProfile: unique[explicitIndex],
                                            home: home) else {
            return unique
        }
        let keepIndex = min(defaultIndex, explicitIndex)
        let dropIndex = max(defaultIndex, explicitIndex)
        unique[keepIndex] = winner
        unique.remove(at: dropIndex)
        return unique
    }

    /// Returns the single preferred profile between default (`~/.claude.json`)
    /// and explicit `~/.claude` (`~/.claude/.claude.json`), or `nil` when both
    /// hold distinct signed-in accounts and should remain separate.
    private static func preferredDefault(defaultProfile: Self, explicitProfile: Self, home: URL) -> Self? {
        let defaultReading = defaultProfile.read(home: home)
        let explicitReading = explicitProfile.read(home: home)
        switch (defaultReading.identity, explicitReading.identity) {
        case (nil, .some): return explicitProfile
        case (.some, nil), (nil, nil): return defaultProfile
        case let (.some(lhs), .some(rhs)):
            guard lhs.representsSameAccount(as: rhs) else { return nil }
            switch (defaultReading.usageFetched, explicitReading.usageFetched) {
            case let (.some(a), .some(b)) where a != b: return b > a ? explicitProfile : defaultProfile
            case (nil, .some): return explicitProfile
            case (.some, nil): return defaultProfile
            default: break
            }
            let defaultModified = (try? defaultProfile.profileURL(home: home)
                .resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            let explicitModified = (try? explicitProfile.profileURL(home: home)
                .resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            return explicitModified > defaultModified ? explicitProfile : defaultProfile
        }
    }

    private static func text(_ value: Any?) -> String? {
        guard let value = value as? String else { return nil }
        let clean = value.components(separatedBy: .controlCharacters).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : String(clean.prefix(254))
    }
}
