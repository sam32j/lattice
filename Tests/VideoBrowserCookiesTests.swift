// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CommonCrypto
import CryptoKit
import Foundation
import SQLite3

/// A browser yt-dlp has no name for, made up here down to its Keychain item.
/// Nothing in these tests asks the Keychain or opens a real browser's files.
enum VideoBrowserCookiesTests {
    private struct Made {
        var host: String, name: String, value: String
        var path = "/", expires: Int64 = 13_420_000_000_000_000, secure = true, httpOnly = false
        var encrypted = true, partition = ""
    }

    static func run(_ suite: TestSuite) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("io.github.sam32j.lattice.tests.video-cookies-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        naming(suite)
        sites(suite)
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            try reading(suite, root: root)
            try refusals(suite, root: root)
            try leftovers(suite, root: root)
            try workflow(suite, root: root)
        } catch { suite.expect(false, "made-up browser: \(error)") }
    }

    private static func reader(_ passwords: [String: String], asked: @escaping (String) -> Void = { _ in }) -> VideoBrowserCookies {
        VideoBrowserCookies(hasKey: { passwords[$0] != nil },
                            password: { asked($0); return passwords[$0].flatMap { $0.isEmpty ? nil : Data($0.utf8) } })
    }

    private static func naming(_ suite: TestSuite) {
        let support = "/Users/test/Library/Application Support/"
        func names(_ known: [String], _ profile: String) -> [String] {
            reader(Dictionary(uniqueKeysWithValues: known.map { ($0 + " Safe Storage", "x") })).keyNames(for: profile)
        }
        suite.expect(names(["Yab", "Chromium"], support + "Yab/Chromium/space-1") == ["Yab", "Chromium"],
                     "a browser that keeps its profiles in a Chromium folder is known by its own name first")
        suite.expect(names(["Arc"], support + "Arc/User Data/Default") == ["Arc"]
                     && names(["Brave"], support + "BraveSoftware/Brave-Browser/Profile 1") == ["Brave"]
                     && names(["Opera"], support + "com.operasoftware.Opera/Default") == ["Opera"]
                     && names(["Crest"], support + "Crest-A16C") == ["Crest"],
                     "the Keychain name is found in the folders the profile lies in")
        suite.expect(names([], support + "Yab/Chromium/space-1").isEmpty && names(["Yab"], "Profile 1").isEmpty,
                     "without a Keychain item or a folder there is no name")
        let known = reader(["Yab Safe Storage": "x", "Chromium Safe Storage": "x"])
        func own(_ browser: VideoSessionBrowser, _ profile: String) -> [String] {
            known.ownKeyNames(for: VideoWebsiteSession(browser: browser, profile: profile))
        }
        suite.expect(own(.chromium, support + "Yab/Chromium/space-1") == ["Yab", "Chromium"]
                     && own(.chromium, support + "Chromium/Default").isEmpty
                     && own(.brave, support + "Yab/Chromium/space-1").isEmpty,
                     "only a browser yt-dlp cannot read itself is read here")

        let sessions = VideoWebsiteSessions(defaults: UserDefaults(suiteName: "io.github.sam32j.lattice.tests.cookies-\(UUID())")!,
                                            cookies: known)
        sessions.saveSession(browser: .chromium, profile: support + "Yab/Chromium/space-1")
        suite.expect(sessions.summaryText == "Yab", "the chosen browser goes by its own name, not Chromium's")
    }

    private static func sites(_ suite: TestSuite) {
        func sites(_ link: String) -> [String] { VideoBrowserCookies.sites(for: URL(string: link)!) }
        suite.expect(sites("https://www.bilibili.com/video/BV1") == sites("https://b23.tv/x")
                     && sites("https://b23.tv/x").contains("bilibili.com"), "a short Bilibili link needs Bilibili's sign-in")
        suite.expect(sites("https://youtu.be/x").contains("google.com"), "YouTube's sign-in is Google's")
        suite.expect(sites("https://player.vimeo.com/1") == ["vimeo.com"] && sites("https://www.bbc.co.uk/x") == ["bbc.co.uk"]
                     && sites("https://www.nicovideo.jp/x") == ["nicovideo.jp"], "any other link needs its own site's cookies only")
    }

    private static let bilibili = URL(string: "https://www.bilibili.com/video/BV1")!

    private static func reading(_ suite: TestSuite, root: URL) throws {
        for version in [23, 24] {
            let profile = root.appendingPathComponent("Application Support/Yab/Chromium/v\(version)")
            try make([Made(host: ".bilibili.com", name: "SESSDATA", value: "signed%2Cin", httpOnly: true),
                      Made(host: "www.bilibili.com", name: "theme", value: "dark", path: "/video", expires: 0, secure: false),
                      Made(host: ".bilibili.com", name: "plain", value: "as is", encrypted: false),
                      Made(host: ".bilibili.com", name: "SESSDATA", value: "embedded", partition: "https://other.example"),
                      Made(host: ".bilibili.com", name: "embeddedOnly", value: "private", partition: "https://other.example"),
                      Made(host: ".notbilibili.com", name: "stranger", value: "no"),
                      Made(host: ".bank.example", name: "account", value: "never")],
                     at: profile, version: version, password: "yab")
            let session = VideoWebsiteSession(browser: .chromium, profile: profile.path)
            var asked: [String] = [], file = "", text = "", modes: [Int] = []
            // The likelier name holds another browser's key.
            let reader = reader(["Yab Safe Storage": "wrong", "Chromium Safe Storage": "yab"]) { asked.append($0) }
            try reader.withArguments(for: session, url: bilibili) { arguments in
                suite.expect(arguments.count == 2 && arguments.first == "--cookies", "yt-dlp is handed a cookie file")
                file = arguments.last ?? ""
                text = try String(contentsOfFile: file, encoding: .utf8)
                for path in [file, (file as NSString).deletingLastPathComponent] {
                    modes.append(try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int ?? 0)
                }
            }
            suite.expect(text == """
                # Netscape HTTP Cookie File

                #HttpOnly_.bilibili.com\tTRUE\t/\tTRUE\t1775526400\tSESSDATA\tsigned%2Cin
                www.bilibili.com\tFALSE\t/video\tFALSE\t0\ttheme\tdark
                .bilibili.com\tTRUE\t/\tTRUE\t1775526400\tplain\tas is

                """, "version \(version): the site's cookies arrive whole, and no other site's (\(text))")
            suite.expect(asked == ["Yab Safe Storage", "Chromium Safe Storage"], "a key that fits nothing gives way to the next")
            suite.expect(modes == [0o600, 0o700], "nobody else may read the cookies meanwhile")
            suite.expect(!FileManager.default.fileExists(atPath: (file as NSString).deletingLastPathComponent),
                         "the cookies are gone as soon as yt-dlp is done")
            // A folder of profiles stands for the one used last.
            suite.expect(VideoBrowserCookies.database(in: profile.deletingLastPathComponent().path)?.lastPathComponent == "Cookies",
                         "a folder of profiles leads to a profile's cookies")
        }
    }

    private static func refusals(_ suite: TestSuite, root: URL) throws {
        let profile = root.appendingPathComponent("Application Support/Yab/Chromium/refused")
        try make([Made(host: ".bilibili.com", name: "SESSDATA", value: "x")], at: profile, version: 24, password: "yab")
        let session = VideoWebsiteSession(browser: .chromium, profile: profile.path)
        func failure(_ passwords: [String: String], _ url: URL = bilibili) -> (VideoBrowserCookies.Failure?, [String]?, Int) {
            var asked = 0, arguments: [String]?
            do {
                try reader(passwords) { _ in asked += 1 }.withArguments(for: session, url: url) { arguments = $0 }
                return (nil, arguments, asked)
            } catch { return (error as? VideoBrowserCookies.Failure, arguments, asked) }
        }
        let refused = failure(["Yab Safe Storage": ""]), wrong = failure(["Yab Safe Storage": "wrong"])
        suite.expect(refused.0 == .keyRefused && refused.1 == nil && wrong.0 == .unreadable && wrong.1 == nil,
                     "cookies that cannot be read are an error to say, not a download with nobody signed in")
        suite.expect(VideoWebsiteFailure.classify(VideoBrowserCookies.Failure.keyRefused) == .browserAccess,
                     "a refused key is shown as trouble reading the browser")
        let elsewhere = failure(["Yab Safe Storage": "yab"], URL(string: "https://vimeo.com/1")!)
        suite.expect(elsewhere.0 == nil && elsewhere.1 == [] && elsewhere.2 == 0,
                     "a site without cookies is visited without asking for the key")
        let chromium = VideoWebsiteSession(browser: .chromium, profile: "/Users/test/Library/Application Support/Chromium/Default")
        let chrome = VideoWebsiteSession(browser: .chrome, profile: "Work")
        for known in [chromium, chrome] {
            try reader(["Chromium Safe Storage": "x"]).withArguments(for: known, url: bilibili) {
                suite.expect($0 == known.arguments, "yt-dlp still reads \(known.browser.rawValue) itself")
            }
        }
        try reader([:]).withArguments(for: nil, url: bilibili) { suite.expect($0.isEmpty, "no session, no cookies") }
        struct Said: LocalizedError { let errorDescription: String? }
        suite.expect(VideoWebsiteFailure.classify(Said(errorDescription: "ERROR: [BiliBili] 1: HTTP Error 412: Precondition Failed")) == .authentication
                     && VideoWebsiteFailure.classify(Said(errorDescription: "ERROR: [generic] 1: HTTP Error 412: Precondition Failed")) == nil,
                     "Bilibili turning a stranger away calls for a sign-in")
    }

    private static func leftovers(_ suite: TestSuite, root: URL) throws {
        let folder = root.appendingPathComponent("tmp"), manager = FileManager.default
        let active = folder.appendingPathComponent(VideoBrowserCookies.folderPrefix + UUID().uuidString)
        let stale = folder.appendingPathComponent(VideoBrowserCookies.folderPrefix + UUID().uuidString)
        for path in [active, stale, folder.appendingPathComponent("someone-elses")] {
            try manager.createDirectory(at: path, withIntermediateDirectories: true)
        }
        let lease = open(active.path, O_RDONLY | O_DIRECTORY | O_EXLOCK | O_NONBLOCK)
        guard lease >= 0 else { suite.expect(false, "the live cookie job owns a lock"); return }
        VideoBrowserCookies.removeLeftovers(in: folder)
        suite.expect(manager.fileExists(atPath: active.path) && !manager.fileExists(atPath: stale.path),
                     "startup removes interrupted jobs immediately and preserves active jobs")
        close(lease)
        VideoBrowserCookies.removeLeftovers(in: folder)
        suite.expect(try manager.contentsOfDirectory(atPath: folder.path) == ["someone-elses"],
                     "releasing the job lock permits cleanup without waiting a day")
    }

    /// Looking a video up and downloading it, each signed in.
    private static func workflow(_ suite: TestSuite, root: URL) throws {
        let manager = FileManager.default, folder = root.appendingPathComponent("workflow")
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        let profile = root.appendingPathComponent("Application Support/Yab/Chromium/workflow")
        try make([Made(host: ".bilibili.com", name: "SESSDATA", value: "x")], at: profile, version: 24, password: "yab")
        let tool = folder.appendingPathComponent("tool"), log = folder.appendingPathComponent("arguments")
        try manager.copyItem(at: URL(fileURLWithPath: "Tests/Fixtures/VideoDownloader/tool.sh"), to: tool)
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tool.path)
        let dependencies = VideoDownloadDependencies(
            tools: Dictionary(uniqueKeysWithValues: VideoDownloadDependencies.required.map { ($0, tool.path) }),
            environment: ["PATH": "/usr/bin:/bin", "LATTICE_TEST_ARGUMENTS": log.path])
        let sessions = VideoWebsiteSessions(defaults: UserDefaults(suiteName: "io.github.sam32j.lattice.tests.cookies-\(UUID())")!,
                                            cookies: reader(["Yab Safe Storage": "yab"]))
        sessions.saveSession(browser: .chromium, profile: profile.path)
        let model = VideoDownloader(discover: { dependencies },
                                    historyStore: DownloadHistoryStore(storeURL: folder.appendingPathComponent("history.json")),
                                    completionFeedback: {}, websiteSessions: sessions)
        func settle() {
            let deadline = Date().addingTimeInterval(5)
            while model.busy, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        }
        model.link = bilibili.absoluteString
        model.fetchInfo(); settle()
        model.selectDestination(folder)
        model.download(); settle()
        let calls = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").filter { $0.contains("--ignore-config") }
        suite.expect(calls.count == 2 && calls.allSatisfy { $0.contains("--cookies /") && !$0.contains("--cookies-from-browser") }
                     && model.output != nil,
                     "both looking the video up and downloading it are signed in (\(calls.count), \(model.error ?? "no error"))")
        model.teardown()
    }

    // MARK: - The made-up browser

    private static func make(_ cookies: [Made], at profile: URL, version: Int, password: String) throws {
        try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
        var handle: OpaquePointer?
        guard sqlite3_open(profile.appendingPathComponent("Cookies").path, &handle) == SQLITE_OK, let handle else {
            throw CocoaError(.fileWriteUnknown)
        }
        defer { sqlite3_close(handle) }
        sqlite3_exec(handle, """
            CREATE TABLE meta(key TEXT, value TEXT);
            INSERT INTO meta VALUES('version', '\(version)');
            CREATE TABLE cookies(creation_utc INTEGER, host_key TEXT, top_frame_site_key TEXT, name TEXT, value TEXT,
                encrypted_value BLOB, path TEXT, expires_utc INTEGER, is_secure INTEGER, is_httponly INTEGER);
            """, nil, nil, nil)
        let key = VideoBrowserCookies.key(from: Data(password.utf8))
        for (index, cookie) in cookies.enumerated() {
            let sealed = cookie.encrypted ? seal(cookie.value, key: key, host: version >= 24 ? cookie.host : nil) : Data()
            let hex = sealed.map { String(format: "%02x", $0) }.joined()
            sqlite3_exec(handle, """
                INSERT INTO cookies VALUES(\(index), '\(cookie.host)', '\(cookie.partition)', '\(cookie.name)',
                    '\(cookie.encrypted ? "" : cookie.value)', x'\(hex)', '\(cookie.path)', \(cookie.expires),
                    \(cookie.secure ? 1 : 0), \(cookie.httpOnly ? 1 : 0));
                """, nil, nil, nil)
        }
    }

    private static func seal(_ value: String, key: Data, host: String?) -> Data {
        var plain = [UInt8]()
        if let host { plain += SHA256.hash(data: Data(host.utf8)) }
        plain += Array(value.utf8)
        var output = [UInt8](repeating: 0, count: plain.count + kCCBlockSizeAES128), length = 0
        CCCrypt(CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding), Array(key), key.count,
                [UInt8](repeating: 0x20, count: kCCBlockSizeAES128), plain, plain.count, &output, output.count, &length)
        return Data("v10".utf8) + Data(output.prefix(length))
    }
}
