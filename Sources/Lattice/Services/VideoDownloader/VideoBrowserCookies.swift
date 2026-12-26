// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CommonCrypto
import CryptoKit
import Foundation
import Security
import SQLite3
import os

/// Sign-ins of a Chromium-based browser that yt-dlp has no name for.
///
/// Every such browser encrypts its cookies with a key of its own, kept in the
/// Keychain as "<Browser> Safe Storage". yt-dlp only looks under the names it
/// knows, so from any other browser it took each cookie and could read none,
/// and the site saw nobody signed in. Here the browser is named by where its
/// profile lies, and yt-dlp is handed the linked site's cookies alone, in a
/// private file that lasts as long as the job.
struct VideoBrowserCookies {
    enum Failure: Error { case unreadable, keyRefused }

    /// Whether the Keychain holds an item of this name. Never asks the person.
    var hasKey: (String) -> Bool = Self.keychainHolds
    /// The item's password, for which macOS asks the person the first time.
    var password: (String) -> Data? = Self.keychainPassword

    private static let suffix = " Safe Storage"
    /// Lattice's own name for its folders of cookies, to clear up after a crash.
    static let folderPrefix = "Lattice-Video-Session-"

    // MARK: - Which browser

    /// The Keychain names a profile's browser may go by, likeliest first: the
    /// folders its profile lies in, outermost first, as in
    /// "Yab/Chromium/Default" or "Arc/User Data/Profile 1".
    func keyNames(for profile: String) -> [String] {
        guard profile.hasPrefix("/") else { return [] }
        var folders = (profile as NSString).standardizingPath.split(separator: "/").map(String.init)
        if let support = folders.firstIndex(of: "Application Support") { folders.removeFirst(support + 1) }
        if folders.count > 1 { folders.removeLast() }
        var names: [String] = []
        for folder in folders where folder != "User Data" {
            for name in [folder, folder.split(separator: ".").last.map(String.init),
                         folder.split(separator: "-").first.map(String.init)].compactMap({ $0 })
            where !names.contains(name) { names.append(name) }
        }
        return names.filter { hasKey($0 + Self.suffix) }
    }

    /// The names for a session yt-dlp cannot read itself; none for the rest.
    func ownKeyNames(for session: VideoWebsiteSession) -> [String] {
        guard session.browser == .chromium else { return [] }
        let names = keyNames(for: session.profile)
        return names.first == "Chromium" ? [] : names
    }

    static func keyTitle(_ name: String) -> String { name + suffix }

    /// The profile's name as its browser shows it.
    static func profileName(of profile: String) -> String? {
        let url = URL(fileURLWithPath: profile)
        guard let data = try? Data(contentsOf: url.deletingLastPathComponent().appendingPathComponent("Local State")),
              let state = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let known = (state["profile"] as? [String: Any])?["info_cache"] as? [String: [String: Any]],
              let name = known[url.lastPathComponent]?["name"] as? String,
              !name.isEmpty else { return nil }
        return name
    }

    // A directory lock distinguishes a live job in either edition of Lattice
    // from a crash. Closing the registry prevents late workers starting at quit.
    private static let sessions = OSAllocatedUnfairLock<Set<URL>?>(initialState: [])

    static func endSessions() {
        let active = sessions.withLock { folders in
            defer { folders = nil }
            return folders ?? []
        }
        for folder in active { try? FileManager.default.removeItem(at: folder) }
    }

    private static func lockFolder(_ folder: URL) -> Int32 {
        open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_EXLOCK | O_NONBLOCK | O_CLOEXEC)
    }

    // MARK: - For yt-dlp

    /// Runs `work` with the arguments that sign yt-dlp in for `url`.
    func withArguments<Result>(for session: VideoWebsiteSession?, url: URL,
                               _ work: ([String]) throws -> Result) throws -> Result {
        guard let session else { return try work([]) }
        let names = ownKeyNames(for: session)
        guard !names.isEmpty else { return try work(session.arguments) }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(Self.folderPrefix + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        let lease = Self.lockFolder(folder)
        guard lease >= 0 else { throw Failure.unreadable }
        defer {
            try? FileManager.default.removeItem(at: folder)
            close(lease)
            _ = Self.sessions.withLock { $0?.remove(folder) }
        }
        guard Self.sessions.withLock({ $0?.insert(folder).inserted == true }) else { throw Failure.unreadable }
        let cookies = try cookies(in: session.profile, keyNames: names, sites: Self.sites(for: url), folder: folder)
        guard !cookies.isEmpty else { return try work([]) }
        let file = folder.appendingPathComponent("cookies.txt")
        guard FileManager.default.createFile(atPath: file.path, contents: Data(Self.netscape(cookies).utf8),
                                             attributes: [.posixPermissions: 0o600]) else { throw Failure.unreadable }
        return try work(["--cookies", file.path])
    }

    static func removeLeftovers(in folder: URL = FileManager.default.temporaryDirectory) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix(folderPrefix) {
            guard UUID(uuidString: String(file.lastPathComponent.dropFirst(folderPrefix.count))) != nil else { continue }
            let lease = lockFolder(file)
            guard lease >= 0 else { continue }
            defer { close(lease) }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// The domains whose cookies a link needs. Some sites sign in elsewhere,
    /// or are linked to under a short name.
    static func sites(for url: URL) -> [String] {
        guard let host = url.host?.lowercased() else { return [] }
        let families = [["youtube.com", "youtu.be", "youtube-nocookie.com", "google.com"],
                        ["bilibili.com", "b23.tv", "bilibili.tv"],
                        ["x.com", "twitter.com", "t.co"],
                        ["facebook.com", "fb.com", "fb.watch"],
                        ["reddit.com", "redd.it"],
                        ["dailymotion.com", "dai.ly"],
                        ["instagram.com", "instagr.am"]]
        if let family = families.first(where: { $0.contains { belongs(host, to: $0) } }) { return family }
        let parts = host.split(separator: ".").map(String.init)
        // "bbc.co.uk" is a site; "co.uk" is not.
        let shared = parts.count > 2 && parts.last?.count == 2
            && ["ac", "co", "com", "edu", "go", "gov", "ne", "net", "or", "org"].contains(parts[parts.count - 2])
        return [parts.suffix(shared ? 3 : 2).joined(separator: ".")]
    }

    private static func belongs(_ host: String, to site: String) -> Bool {
        host == site || host.hasSuffix("." + site)
    }

    // MARK: - Reading

    struct Cookie: Equatable {
        var host: String
        var path: String
        var name: String
        var value: String
        /// Seconds since 1970; none for a cookie of the browser's session.
        var expires: Int64?
        var secure: Bool
        var httpOnly: Bool
    }

    private struct Row {
        var cookie: Cookie
        var encrypted: Data
    }

    func cookies(in profile: String, keyNames: [String], sites: [String], folder: URL) throws -> [Cookie] {
        guard let database = Self.database(in: profile) else { throw Failure.unreadable }
        let (version, rows) = try Self.snapshot(database, in: folder, sites: sites)
        let encrypted = rows.filter { !$0.encrypted.isEmpty }
        guard !encrypted.isEmpty else { return rows.map(\.cookie) }
        var refused = false
        for name in keyNames {
            guard let password = password(name + Self.suffix) else { refused = true; continue }
            let key = Self.key(from: password)
            func read(_ row: Row) -> Cookie? {
                guard !row.encrypted.isEmpty else { return row.cookie }
                guard let value = Self.decrypt(row.encrypted, key: key, host: row.cookie.host,
                                               namesHost: version >= 24) else { return nil }
                var cookie = row.cookie
                cookie.value = value
                return cookie
            }
            // The wrong browser's key reads nothing at all.
            guard encrypted.contains(where: { read($0) != nil }) else { continue }
            return rows.compactMap(read)
        }
        throw refused ? Failure.keyRefused : Failure.unreadable
    }

    /// Some browsers hold an exclusive database lock. Accept a private copy
    /// only if the database and both sidecars stayed unchanged throughout.
    private static func snapshot(_ source: URL, in folder: URL, sites: [String]) throws -> (Int, [Row]) {
        let manager = FileManager.default
        let suffixes = ["", "-journal", "-wal"]
        func stamps() throws -> [[Int64]?] {
            try suffixes.map { suffix in
                var info = stat()
                guard lstat(source.path + suffix, &info) == 0 else {
                    if errno == ENOENT && !suffix.isEmpty { return nil }
                    throw Failure.unreadable
                }
                guard info.st_mode & S_IFMT == S_IFREG else { throw Failure.unreadable }
                return [Int64(bitPattern: info.st_ino), info.st_size, Int64(info.st_ctimespec.tv_sec),
                        Int64(info.st_ctimespec.tv_nsec), Int64(info.st_mtimespec.tv_sec), Int64(info.st_mtimespec.tv_nsec)]
            }
        }
        for _ in 0..<3 {
            let attempt = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try manager.createDirectory(at: attempt, withIntermediateDirectories: false)
            defer { try? manager.removeItem(at: attempt) }
            let copy = attempt.appendingPathComponent("Cookies")
            let before = try stamps()
            do {
                for (suffix, stamp) in zip(suffixes, before) where stamp != nil {
                    try manager.copyItem(atPath: source.path + suffix, toPath: copy.path + suffix)
                }
            } catch {
                if try stamps() != before { continue }
                throw Failure.unreadable
            }
            if try stamps() == before { return try rows(in: copy, sites: sites) }
        }
        throw Failure.unreadable
    }

    /// The profile's own cookies, or for a folder of profiles those used last.
    static func database(in profile: String) -> URL? {
        let manager = FileManager.default
        let root = URL(fileURLWithPath: profile, isDirectory: true)
        func files(_ folder: URL) -> [URL] {
            ["Network/Cookies", "Cookies"].map { folder.appendingPathComponent($0) }
                .filter { manager.fileExists(atPath: $0.path) }
        }
        if let own = files(root).first { return own }
        let folders = (try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        func changed(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        return folders.flatMap(files).max { changed($0) < changed($1) }
    }

    private static func rows(in database: URL, sites: [String]) throws -> (version: Int, rows: [Row]) {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(database.path, &handle, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw Failure.unreadable
        }
        defer { sqlite3_close(handle) }
        func each(_ query: String, _ row: (OpaquePointer) -> Void) throws {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, query, -1, &statement, nil) == SQLITE_OK, let statement else {
                throw Failure.unreadable
            }
            defer { sqlite3_finalize(statement) }
            var status = sqlite3_step(statement)
            while status == SQLITE_ROW {
                row(statement)
                status = sqlite3_step(statement)
            }
            guard status == SQLITE_DONE else { throw Failure.unreadable }
        }
        func text(_ statement: OpaquePointer, _ column: Int32) -> String {
            sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
        }
        var version = 0
        try each("SELECT value FROM meta WHERE key = 'version'") { version = Int(text($0, 0)) ?? 0 }
        var columns = Set<String>()
        try each("PRAGMA table_info(cookies)") { columns.insert(text($0, 1)) }
        // Netscape jars cannot represent an embedding-site partition.
        let order = columns.contains("top_frame_site_key") ? "WHERE top_frame_site_key = '' ORDER BY creation_utc" : ""
        var rows: [String: Row] = [:], places: [String] = []
        try each("""
            SELECT host_key, path, name, value, encrypted_value, expires_utc, is_secure, is_httponly FROM cookies \(order)
            """) { statement in
            let host = text(statement, 0)
            guard sites.contains(where: { belongs(host.hasPrefix(".") ? String(host.dropFirst()) : host, to: $0) }) else { return }
            let length = Int(sqlite3_column_bytes(statement, 4)), microseconds = sqlite3_column_int64(statement, 5)
            let cookie = Cookie(host: host, path: text(statement, 1), name: text(statement, 2), value: text(statement, 3),
                                // Counted from 1601.
                                expires: microseconds == 0 ? nil : microseconds / 1_000_000 - 11_644_473_600,
                                secure: sqlite3_column_int(statement, 6) != 0,
                                httpOnly: sqlite3_column_int(statement, 7) != 0)
            let encrypted = cookie.value.isEmpty && length > 0
                ? sqlite3_column_blob(statement, 4).map { Data(bytes: $0, count: length) } ?? Data() : Data()
            let place = [host, cookie.path, cookie.name].joined(separator: "\t")
            if rows.updateValue(Row(cookie: cookie, encrypted: encrypted), forKey: place) == nil { places.append(place) }
        }
        return (version, places.compactMap { rows[$0] })
    }

    // MARK: - Decrypting

    /// As Chromium derives it on macOS.
    static func key(from password: Data) -> Data {
        let salt = Array("saltysalt".utf8)
        var key = [UInt8](repeating: 0, count: kCCKeySizeAES128)
        password.withUnsafeBytes { bytes in
            _ = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), bytes.bindMemory(to: CChar.self).baseAddress,
                                     password.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1),
                                     1003, &key, key.count)
        }
        return Data(key)
    }

    static func decrypt(_ value: Data, key: Data, host: String, namesHost: Bool) -> String? {
        guard value.prefix(3) == Data("v10".utf8) else { return nil }
        let input = Array(value.dropFirst(3)), blank = [UInt8](repeating: 0x20, count: kCCBlockSizeAES128)
        var output = [UInt8](repeating: 0, count: input.count + kCCBlockSizeAES128), length = 0
        let status = CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                             Array(key), key.count, blank, input, input.count, &output, output.count, &length)
        guard status == kCCSuccess else { return nil }
        var plain = output.prefix(length)
        if namesHost {
            // The value follows a digest of the host it was set for.
            guard plain.prefix(SHA256.byteCount).elementsEqual(SHA256.hash(data: Data(host.utf8))) else { return nil }
            plain = plain.dropFirst(SHA256.byteCount)
        }
        return String(bytes: plain, encoding: .utf8)
    }

    // MARK: - Writing

    static func netscape(_ cookies: [Cookie]) -> String {
        let lines = cookies.compactMap { cookie -> String? in
            let fields = [(cookie.httpOnly ? "#HttpOnly_" : "") + cookie.host,
                          cookie.host.hasPrefix(".") ? "TRUE" : "FALSE", cookie.path,
                          cookie.secure ? "TRUE" : "FALSE", String(cookie.expires ?? 0), cookie.name, cookie.value]
            guard !fields.contains(where: { $0.contains(where: { $0 == "\t" || $0.isNewline }) }) else { return nil }
            return fields.joined(separator: "\t")
        }
        return (["# Netscape HTTP Cookie File", ""] + lines).joined(separator: "\n") + "\n"
    }

    // MARK: - Keychain

    private static let lock = NSLock()
    private static var passwords: [String: Data] = [:]
    private static var known: [String: Bool] = [:]

    private static func query(_ service: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecMatchLimit as String: kSecMatchLimitOne]
    }

    private static func keychainHolds(_ service: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if known[service] == true { return true }
        var query = query(service)
        query[kSecReturnAttributes as String] = true
        let found = SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
        known[service] = found
        return found
    }

    /// Kept while Lattice runs: looking a video up and downloading it would
    /// otherwise ask twice.
    private static func keychainPassword(_ service: String) -> Data? {
        lock.lock()
        let kept = passwords[service]
        lock.unlock()
        if let kept { return kept }
        var query = query(service)
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        lock.lock()
        passwords[service] = data
        lock.unlock()
        return data
    }
}
