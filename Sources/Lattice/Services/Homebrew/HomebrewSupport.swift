// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Darwin
import Foundation

enum HomebrewPackageKind: String, CaseIterable, Identifiable {
    case cask
    case formula

    var id: String { rawValue }
}

struct HomebrewPackage: Identifiable, Hashable {
    let kind: HomebrewPackageKind
    let name: String
    var displayName: String
    var desc: String?
    var installedVersion: String?
    var stableVersion: String?
    var homepage: String?
    var popularity: HomebrewPopularity?
    var update: HomebrewPackageUpdate?
    /// nil when brew does not report it (older brew, casks, search results).
    var installedOnRequest: Bool?
    /// Installed formulae this package needs, as brew names them: the runtime
    /// closure for a formula, the declared formulae for a cask.
    var requires: [String] = []

    var id: String { "\(kind.rawValue):\(name)" }
    var isInstalled: Bool { installedVersion != nil }
    var hasUpdateAvailable: Bool { update != nil }
    var versionText: String? { installedVersion ?? stableVersion }
}

enum HomebrewSearchResults {
    static func reconciled(_ results: [HomebrewPackage],
                           installed: [HomebrewPackage]) -> [HomebrewPackage] {
        let installedByID = Dictionary(uniqueKeysWithValues: installed.map { ($0.id, $0) })
        return results.map { result in
            if var current = installedByID[result.id] {
                current.popularity = result.popularity ?? current.popularity
                return current
            }
            var current = result
            current.installedVersion = nil
            current.update = nil
            return current
        }
    }
}

struct HomebrewPackageUpdate: Hashable {
    let kind: HomebrewPackageKind
    let name: String
    let installedVersions: [String]
    let currentVersion: String
    let isPinned: Bool

    var id: String { "\(kind.rawValue):\(name)" }

    var installedText: String {
        installedVersions.joined(separator: ", ")
    }

    var versionSummary: String {
        let installed = installedText
        return installed.isEmpty ? currentVersion : "\(installed) -> \(currentVersion)"
    }
}

/// An installed cask as the catalog describes it, including which app
/// bundles it drops into the Applications folder. The app update check needs
/// that link to read the version the app itself reports.
struct HomebrewCaskRecord: Hashable {
    let token: String
    let displayName: String
    let installedVersion: String?
    let appFileNames: [String]
    let appPaths: [String]

    init(token: String,
         displayName: String,
         installedVersion: String?,
         appFileNames: [String],
         appPaths: [String] = []) {
        self.token = token
        self.displayName = displayName
        self.installedVersion = installedVersion
        self.appFileNames = appFileNames
        self.appPaths = appPaths
    }
}

enum HomebrewOwnershipError: Error {
    case unavailable
}

enum HomebrewOwnershipSupport {
    /// Resolves a package only when its catalog points at this exact app. A
    /// same-named copy elsewhere must never make an unrelated package eligible
    /// for a destructive command.
    static func packageManagingApplication(atPath rawPath: String,
                                           installed: [HomebrewCaskRecord]) -> Result<HomebrewPackage?, HomebrewOwnershipError> {
        let path = URL(fileURLWithPath: rawPath).standardizedFileURL.path
        let exact = installed.filter { record in
            record.appPaths.contains {
                URL(fileURLWithPath: $0).standardizedFileURL.path == path
            }
        }
        if exact.count == 1 {
            return .success(package(from: exact[0]))
        }
        let name = URL(fileURLWithPath: path).lastPathComponent
        guard exact.isEmpty,
              !installed.contains(where: { $0.appPaths.isEmpty && $0.appFileNames.contains(name) }) else {
            // A missing target or multiple owners cannot authorize either a
            // package command or ordinary removal of a possibly managed app.
            return .failure(.unavailable)
        }
        return .success(nil)
    }

    private static func package(from record: HomebrewCaskRecord) -> HomebrewPackage {
        HomebrewPackage(kind: .cask,
                        name: record.token,
                        displayName: record.displayName,
                        desc: nil,
                        installedVersion: record.installedVersion,
                        stableVersion: nil,
                        homepage: nil)
    }
}

enum HomebrewDependencyGraph {
    static func display(_ visible: [HomebrewPackage],
                        installed: [HomebrewPackage],
                        groupDependencies: Bool) -> (rows: [HomebrewPackage],
                                                     dependencies: [String: [HomebrewPackage]],
                                                     orphans: [HomebrewPackage]) {
        if groupDependencies { return fold(visible, installed: installed) }
        return (visible, [:], [])
    }

    /// Splits installed packages into rows the person asked for and, under
    /// each, the installed dependencies it reaches. Only packages in `visible`
    /// become rows, so a filter never hides a dependency whose parent it hid.
    /// A dependency nothing visible reaches stays a row of its own. One with a
    /// pending update stays under its parents, and those parents move up with
    /// the packages that have updates. A dependency no installed package needs
    /// any more is an orphan, listed apart with its update if it has one.
    static func fold(_ visible: [HomebrewPackage],
                     installed: [HomebrewPackage]) -> (rows: [HomebrewPackage],
                                                       dependencies: [String: [HomebrewPackage]],
                                                       orphans: [HomebrewPackage]) {
        guard installed.contains(where: { $0.installedOnRequest != nil }) else { return (visible, [:], []) }
        var byName: [String: HomebrewPackage] = [:]
        for package in installed where package.kind == .formula {
            byName[package.name] = package
            // Dependency lists name core formulae by their short token.
            let short = (package.name as NSString).lastPathComponent
            if byName[short] == nil { byName[short] = package }
        }

        let visibleIDs = Set(visible.map(\.id))
        var dependencies: [String: [HomebrewPackage]] = [:]
        var reached: Set<String> = []
        var needed: Set<String> = []
        for root in installed where root.installedOnRequest != false {
            var seen: Set<String> = [root.id]
            var found: [HomebrewPackage] = []
            var queue = root.requires
            while let next = queue.popLast() {
                guard let package = byName[next], seen.insert(package.id).inserted else { continue }
                found.append(package)
                queue += package.requires
            }
            needed.formUnion(found.map(\.id))
            guard visibleIDs.contains(root.id), !found.isEmpty else { continue }
            dependencies[root.id] = found.sorted {
                $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
            reached.formUnion(found.map(\.id))
        }
        let listed = visible.filter {
            $0.installedOnRequest != false || (needed.contains($0.id) && !reached.contains($0.id))
        }
        let hasUpdates: (HomebrewPackage) -> Bool = { package in
            package.hasUpdateAvailable || dependencies[package.id]?.contains(where: \.hasUpdateAvailable) == true
        }
        let rows = listed.filter(hasUpdates) + listed.filter { !hasUpdates($0) }
        let orphans = visible.filter {
            $0.installedOnRequest == false && !needed.contains($0.id)
        }
        return (rows, dependencies, orphans)
    }
}

enum HomebrewPackageOrdering {
    static func updatesFirst(_ packages: [HomebrewPackage]) -> [HomebrewPackage] {
        packages.filter(\.hasUpdateAvailable) + packages.filter { !$0.hasUpdateAvailable }
    }
}

struct HomebrewPopularity: Hashable {
    let count: Int
    let rank: Int?
    let days: Int

    var compactCount: String {
        HomebrewAnalytics.compactCount(count)
    }

    var decimalCount: String {
        HomebrewAnalytics.decimalCount(count)
    }
}

struct HomebrewCommand: Equatable {
    let executable: String
    let arguments: [String]
}

struct HomebrewOperation {
    enum Action {
        case install
        case uninstall
        case upgrade
        case upgradeAll
        case updateHomebrew
        case cleanup

        var clearsSelectionOnSuccess: Bool {
            switch self {
            case .uninstall:
                return true
            case .install, .upgrade, .upgradeAll, .updateHomebrew, .cleanup:
                return false
            }
        }

        var runningSystemImage: String {
            switch self {
            case .install:
                return "arrow.down.circle.fill"
            case .uninstall:
                return "trash.circle.fill"
            case .upgrade, .upgradeAll:
                return "arrow.up.circle.fill"
            case .updateHomebrew:
                return "arrow.triangle.2.circlepath"
            case .cleanup:
                return "sparkles"
            }
        }
    }

    let action: Action
    let package: HomebrewPackage?
}

enum HomebrewOperationPhase: Equatable {
    case preparing
    case downloading
    case installing
    case uninstalling
    case upgrading
    case cleaning
    case finalizing
    case refreshing
}

enum HomebrewOperationResult: Equatable {
    case running
    case succeeded
    case failed
    case cancelled
    case needsTerminal
}

struct HomebrewOperationStatus: Equatable {
    var action: HomebrewOperation.Action
    var package: HomebrewPackage?
    var phase: HomebrewOperationPhase
    var result: HomebrewOperationResult
    var progressFraction: Double?
    var startedAt: Date
    var finishedAt: Date?
    var lastActivity: String?

    var isActive: Bool {
        result == .running
    }

    var targetID: String {
        package?.id ?? "homebrew:\(action)"
    }
}

/// A command handed to the person's own terminal, never a named app: an
/// executable file with no extension, which macOS types as a Unix executable
/// and opens with the app the person chose to run those. A `.command` file
/// would not do, because Terminal keeps that type even on a Mac where another
/// terminal runs every other script. The file deletes itself as it starts,
/// then passes the command to the login shell, which reads it in its own
/// syntax, as it did when Terminal typed it in.
enum HomebrewTerminalScript {
    static func contents(command: String, shellPath: String) -> String {
        let shell = shellPath.isEmpty ? "/bin/sh" : shellPath
        // csh and tcsh accept -l only as their sole argument. Their interactive
        // command mode still reads the shell's startup configuration.
        let name = URL(fileURLWithPath: shell).lastPathComponent
        let arguments = ["csh", "tcsh"].contains(name) ? "-i -c" : "-l -i -c"
        return """
        #!/bin/sh
        rm -f -- "$0"
        exec \(HomebrewCommandBuilder.shellQuote(shell)) \(arguments) \(HomebrewCommandBuilder.shellQuote(command))

        """
    }

    /// Readable and runnable by the person alone, in their own temporary folder.
    static func write(command: String,
                      shellPath: String = HomebrewCommandBuilder.currentShellPath,
                      directory: URL = FileManager.default.temporaryDirectory) throws -> URL {
        let url = directory.appendingPathComponent("lattice-homebrew-\(UUID().uuidString)")
        let data = Data(contents(command: command, shellPath: shellPath).utf8)
        guard FileManager.default.createFile(atPath: url.path, contents: data,
                                             attributes: [.posixPermissions: 0o700]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        return url
    }
}

enum HomebrewCommandBuilder {
    static let candidatePaths = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]
    static let installerCommand = #"/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)""#
    static var currentShellPath: String {
        if let shell = getpwuid(getuid())?.pointee.pw_shell {
            return String(cString: shell)
        }
        return ProcessInfo.processInfo.environment["SHELL"] ?? ""
    }

    static func installed(brewPath: String) -> HomebrewCommand {
        HomebrewCommand(executable: brewPath, arguments: ["info", "--json=v2", "--installed"])
    }

    static func outdated(brewPath: String) -> HomebrewCommand {
        HomebrewCommand(executable: brewPath, arguments: ["outdated", "--json=v2"])
    }

    /// Casks the plain listing hides because they carry their own updater.
    /// Those are exactly the apps the update check is for, so it asks for
    /// them explicitly and then checks each app bundle before believing the
    /// answer (see `AppUpdatesSupport.packageUpdates`).
    static func outdatedCasksIncludingSelfUpdating(brewPath: String) -> HomebrewCommand {
        HomebrewCommand(executable: brewPath,
                        arguments: ["outdated", "--cask", "--greedy", "--json=v2"])
    }

    static func upgradeCasks(brewPath: String, tokens: [String]) -> HomebrewCommand? {
        let valid = tokens.filter(isValidToken)
        guard !valid.isEmpty else { return nil }
        return HomebrewCommand(executable: brewPath,
                               arguments: ["upgrade", "--cask", "--greedy"] + valid)
    }

    static func update(brewPath: String) -> HomebrewCommand {
        HomebrewCommand(executable: brewPath, arguments: ["update"])
    }

    static func search(brewPath: String, kind: HomebrewPackageKind, query: String) -> HomebrewCommand {
        let flag = kind == .formula ? "--formula" : "--cask"
        return HomebrewCommand(executable: brewPath, arguments: ["search", flag, query])
    }

    static func details(brewPath: String, package: HomebrewPackage) -> HomebrewCommand {
        let flag = package.kind == .formula ? "--formula" : "--cask"
        return HomebrewCommand(executable: brewPath, arguments: ["info", "--json=v2", flag, package.name])
    }

    static func install(brewPath: String, package: HomebrewPackage) -> HomebrewCommand {
        var args = ["install"]
        if package.kind == .cask { args.append("--cask") }
        args.append(package.name)
        return HomebrewCommand(executable: brewPath, arguments: args)
    }

    static func uninstall(brewPath: String, package: HomebrewPackage) -> HomebrewCommand {
        var args = ["uninstall"]
        if package.kind == .cask { args.append("--cask") }
        args.append(package.name)
        return HomebrewCommand(executable: brewPath, arguments: args)
    }

    static func upgrade(brewPath: String, package: HomebrewPackage) -> HomebrewCommand {
        var args = ["upgrade"]
        if package.kind == .cask { args.append("--cask") }
        args.append(package.name)
        return HomebrewCommand(executable: brewPath, arguments: args)
    }

    static func upgradeAll(brewPath: String) -> HomebrewCommand {
        HomebrewCommand(executable: brewPath, arguments: ["upgrade"])
    }

    static func cleanup(brewPath: String) -> HomebrewCommand {
        HomebrewCommand(executable: brewPath, arguments: ["cleanup", "--prune=all", "-s"])
    }

    static func cleanupDryRun(brewPath: String) -> HomebrewCommand {
        HomebrewCommand(executable: brewPath, arguments: ["cleanup", "--prune=all", "-s", "--dry-run"])
    }

    static func isValidToken(_ token: String) -> Bool {
        guard !token.isEmpty,
              !token.hasPrefix("-"),
              !token.contains(".."),
              !token.contains("//") else { return false }
        return token.range(of: #"^[A-Za-z0-9][A-Za-z0-9._+@/-]*$"#,
                           options: .regularExpression) != nil
    }

    static func shellCommand(_ command: HomebrewCommand) -> String {
        ([command.executable] + command.arguments).map(shellQuote).joined(separator: " ")
    }

    /// Homebrew 6 refuses to load packages from taps the user never
    /// confirmed ("Refusing to load formula x from untrusted tap owner/repo")
    /// and only offers an interactive prompt in a terminal. The tap name is
    /// extracted here so the app can offer the trust step as one click.
    static func untrustedTapName(fromOutput output: String) -> String? {
        guard let range = output.range(of: #"from untrusted tap ([A-Za-z0-9._-]+/[A-Za-z0-9._-]+)"#,
                                       options: .regularExpression) else { return nil }
        let name = String(output[range])
            .replacingOccurrences(of: "from untrusted tap ", with: "")
            // The refusal ends the sentence right after the name.
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return isValidToken(name) ? name : nil
    }

    static func trustTap(brewPath: String, tap: String) -> HomebrewCommand {
        HomebrewCommand(executable: brewPath, arguments: ["trust", "--tap", tap])
    }

    static func needsTerminalFallback(output: String) -> Bool {
        let lower = output.lowercased()
        return lower.contains("sudo:")
            || lower.contains("a terminal is required")
            || lower.contains("password is required")
            || lower.contains("password:")
            || lower.contains("administrator privileges")
    }

    static func shellQuote(_ value: String) -> String {
        if value.range(of: #"^[A-Za-z0-9._+@%/=:,-]+$"#, options: .regularExpression) != nil {
            return value
        }
        return "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func shellEnvLine(brewPath: String,
                             shellPath: String = HomebrewCommandBuilder.currentShellPath) -> String {
        if URL(fileURLWithPath: shellPath).lastPathComponent == "fish" {
            return "eval (\(shellQuote(brewPath)) shellenv fish)"
        }
        return #"eval "$(\#(shellQuote(brewPath)) shellenv)""#
    }

    static func shellProfilePath(homeDirectory: String = NSHomeDirectory(),
                                 shellPath: String = HomebrewCommandBuilder.currentShellPath) -> String {
        switch URL(fileURLWithPath: shellPath).lastPathComponent {
        case "bash":
            return "\(homeDirectory)/.bash_profile"
        case "fish":
            return "\(homeDirectory)/.config/fish/config.fish"
        case "zsh":
            return "\(homeDirectory)/.zprofile"
        default:
            return "\(homeDirectory)/.profile"
        }
    }

    static func shellProfilePathsToCheck(homeDirectory: String = NSHomeDirectory(),
                                         shellPath: String = HomebrewCommandBuilder.currentShellPath) -> [String] {
        let primary = shellProfilePath(homeDirectory: homeDirectory, shellPath: shellPath)
        let common = [
            "\(homeDirectory)/.config/fish/config.fish",
            "\(homeDirectory)/.zprofile",
            "\(homeDirectory)/.zshrc",
            "\(homeDirectory)/.bash_profile",
            "\(homeDirectory)/.bashrc",
            "\(homeDirectory)/.profile",
        ]
        // zsh reads its other startup files from ZDOTDIR when ~/.zshenv sets
        // it, as dotfile setups that keep them under ~/.config/zsh do.
        let zdotdirFiles = zshDotDirectory(homeDirectory: homeDirectory).map { directory in
            [".zprofile", ".zshrc", ".zshenv", ".zlogin"].map { "\(directory)/\($0)" }
        } ?? []
        return ([primary] + common + zdotdirFiles).reduce(into: [String]()) { result, path in
            if !result.contains(path) {
                result.append(path)
            }
        }
    }

    /// The ZDOTDIR `~/.zshenv` exports, with `$HOME` and `~` expanded; nil
    /// when it sets none or points back at the home folder.
    static func zshDotDirectory(homeDirectory: String = NSHomeDirectory()) -> String? {
        guard let contents = try? String(contentsOfFile: "\(homeDirectory)/.zshenv", encoding: .utf8) else { return nil }
        for raw in contents.split(separator: "\n") {
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.hasPrefix("#") else { continue }
            if line.hasPrefix("export ") { line = String(line.dropFirst("export ".count)) }
            guard line.hasPrefix("ZDOTDIR=") else { continue }
            var value = String(line.dropFirst("ZDOTDIR=".count))
            if let comment = value.range(of: " #") { value = String(value[..<comment.lowerBound]) }
            value = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
            value = value.replacingOccurrences(of: "${HOME}", with: homeDirectory)
                .replacingOccurrences(of: "$HOME", with: homeDirectory)
            if value.hasPrefix("~") { value = homeDirectory + value.dropFirst() }
            guard !value.isEmpty, value != homeDirectory, !value.contains("$") else { return nil }
            return value
        }
        return nil
    }

    /// Whether a startup file sets Homebrew up: the exact line Lattice would
    /// write, or any uncommented `brew shellenv` call, however it is spelled.
    static func setsUpHomebrew(_ contents: String, expectedLine: String) -> Bool {
        if contents.contains(expectedLine) { return true }
        return contents.split(separator: "\n").contains { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return !trimmed.hasPrefix("#") && trimmed.contains("brew shellenv")
        }
    }

    static func shellConfigCommand(brewPath: String,
                                   homeDirectory: String = NSHomeDirectory(),
                                   shellPath: String = HomebrewCommandBuilder.currentShellPath) -> String {
        let profile = shellProfilePath(homeDirectory: homeDirectory, shellPath: shellPath)
        let profileDirectory = URL(fileURLWithPath: profile).deletingLastPathComponent().path
        let line = shellEnvLine(brewPath: brewPath, shellPath: shellPath)
        let setup = [
            "PROFILE=\(shellQuote(profile))",
            "LINE=\(shellQuote(line))",
            "/bin/mkdir -p \(shellQuote(profileDirectory))",
            #"/usr/bin/touch "$PROFILE""#,
            #"if /usr/bin/grep -qxF "$LINE" "$PROFILE" 2>/dev/null; then echo "Homebrew shell setup already exists in $PROFILE"; else { echo; echo "$LINE"; } >> "$PROFILE"; echo "Added Homebrew shell setup to $PROFILE"; fi"#,
        ].joined(separator: "; ")
        return [
            "/bin/sh -c \(shellQuote(setup))",
            line,
            "brew --version",
        ].joined(separator: "; ")
    }
}

enum HomebrewAnalytics {
    static let defaultDays = 30

    static func url(kind: HomebrewPackageKind, days: Int = defaultDays) -> URL {
        let category = kind == .formula ? "install-on-request/homebrew-core" : "cask-install/homebrew-cask"
        return URL(string: "https://formulae.brew.sh/api/analytics/\(category)/\(days)d.json")!
    }

    static func parse(_ data: Data,
                      kind: HomebrewPackageKind,
                      days: Int = defaultDays) throws -> [String: HomebrewPopularity] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        let counts = counts(from: root, kind: kind)
        let rankedTokens = counts.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key.localizedCaseInsensitiveCompare(rhs.key) == .orderedAscending
        }
        return Dictionary(uniqueKeysWithValues: rankedTokens.enumerated().map { index, element in
            (element.key, HomebrewPopularity(count: element.value, rank: index + 1, days: days))
        })
    }

    static func enrichAndSort(_ packages: [HomebrewPackage],
                              popularity: [String: HomebrewPopularity]) -> [HomebrewPackage] {
        packages
            .map { package in
                var copy = package
                copy.popularity = popularity[package.name]
                return copy
            }
            .sorted { lhs, rhs in
                switch (lhs.popularity?.count, rhs.popularity?.count) {
                case let (left?, right?) where left != right:
                    return left > right
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
                }
            }
    }

    static func compactCount(_ count: Int) -> String {
        if count >= 1_000_000 {
            let value = Double(count) / 1_000_000
            return value >= 10 ? "\(Int(value.rounded()))M" : String(format: "%.1fM", locale: MetricFormat.locale, value)
        }
        if count >= 1_000 {
            let value = Double(count) / 1_000
            return value >= 10 ? "\(Int(value.rounded()))K" : String(format: "%.1fK", locale: MetricFormat.locale, value)
        }
        return "\(max(count, 0))"
    }

    static func decimalCount(_ count: Int) -> String {
        NumberFormatter.localizedString(from: NSNumber(value: max(count, 0)), number: .decimal)
    }

    private static func counts(from root: [String: Any],
                               kind: HomebrewPackageKind) -> [String: Int] {
        if let grouped = root["formulae"] as? [String: [[String: Any]]] {
            let nameKey = kind == .formula ? "formula" : "cask"
            return grouped.reduce(into: [String: Int]()) { result, entry in
                guard HomebrewCommandBuilder.isValidToken(entry.key) else { return }
                let count = countForGroupedRecords(entry.value, token: entry.key, nameKey: nameKey)
                if count > 0 {
                    result[entry.key] = count
                }
            }
        }

        if let items = root["items"] as? [[String: Any]] {
            let nameKey = kind == .formula ? "formula" : "cask"
            return items.reduce(into: [String: Int]()) { result, item in
                guard let token = item[nameKey] as? String,
                      HomebrewCommandBuilder.isValidToken(token),
                      let count = intCount(item["count"]) else { return }
                result[token, default: 0] += count
            }
        }

        return [:]
    }

    private static func countForGroupedRecords(_ records: [[String: Any]],
                                               token: String,
                                               nameKey: String) -> Int {
        if let exact = records.first(where: { ($0[nameKey] as? String) == token }),
           let count = intCount(exact["count"]) {
            return count
        }
        return records.reduce(0) { total, record in
            total + (intCount(record["count"]) ?? 0)
        }
    }

    private static func intCount(_ value: Any?) -> Int? {
        if let int = value as? Int { return int }
        guard let string = value as? String else { return nil }
        let digits = string.filter(\.isNumber)
        return digits.isEmpty ? nil : Int(digits)
    }
}

enum HomebrewProgressParser {
    private static let percentageRegex = try? NSRegularExpression(pattern: #"([0-9]{1,3}(?:\.[0-9]+)?)%"#)
    private static let ansiRegex = try? NSRegularExpression(pattern: #"\u001B\[[0-9;?]*[ -/]*[@-~]"#)

    static func progressFraction(in output: String) -> Double? {
        var latest: Double?
        guard let regex = percentageRegex else { return nil }
        let range = NSRange(output.startIndex..<output.endIndex, in: output)
        regex.enumerateMatches(in: output, range: range) { match, _, _ in
            guard let match,
                  let valueRange = Range(match.range(at: 1), in: output),
                  let value = Double(output[valueRange]) else { return }
            latest = min(max(value / 100, 0), 1)
        }
        return latest
    }

    static func phase(in output: String,
                      action: HomebrewOperation.Action) -> HomebrewOperationPhase? {
        let lower = stripANSI(output).lowercased()
        if action == .cleanup {
            if lower.contains("removing:")
                || lower.contains("pruning")
                || lower.contains("autoremoving")
                || lower.contains("cleanup")
                || lower.contains("cleaning") {
                return .cleaning
            }
            return nil
        }
        if lower.contains("downloading")
            || lower.contains("fetching")
            || lower.contains("downloaded") {
            return .downloading
        }
        if lower.contains("uninstalling")
            || lower.contains("zap")
            || lower.contains("purging") {
            return .uninstalling
        }
        if lower.contains("upgrading")
            || lower.contains("upgraded") {
            return .upgrading
        }
        if action == .updateHomebrew,
           (lower.contains("updating")
            || lower.contains("updated")
            || lower.contains("already up-to-date")
            || lower.contains("already up to date")) {
            return .refreshing
        }
        if lower.contains("installing")
            || lower.contains("pouring")
            || lower.contains("moving app")
            || lower.contains("linking") {
            switch action {
            case .uninstall:
                return .uninstalling
            case .upgrade, .upgradeAll:
                return .upgrading
            case .updateHomebrew:
                return .refreshing
            case .cleanup:
                return .cleaning
            case .install:
                return .installing
            }
        }
        if lower.contains("cleanup")
            || lower.contains("cleaning")
            || lower.contains("caveats")
            || lower.contains("summary")
            || lower.contains("installed!")
            || lower.contains("uninstalled") {
            return .finalizing
        }
        return nil
    }

    static func activity(in output: String) -> String? {
        lines(in: output).reversed().first { line in
            let stripped = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !stripped.isEmpty,
                  !stripped.hasPrefix("$ "),
                  !isMostlyProgressSymbols(stripped) else { return false }
            return true
        }
    }

    static func visibleError(from output: String) -> String {
        let candidates = lines(in: output).filter { line in
            let stripped = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return !stripped.isEmpty
                && !stripped.hasPrefix("$ ")
                && !isMostlyProgressSymbols(stripped)
        }
        return candidates.suffix(3).joined(separator: "\n")
    }

    private static func lines(in output: String) -> [String] {
        stripANSI(output)
            .replacingOccurrences(of: "\r", with: "\n")
            .split(whereSeparator: \.isNewline)
            .map(cleanLine)
    }

    private static func cleanLine(_ line: Substring) -> String {
        var value = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasPrefix("==>") {
            value.removeFirst(3)
            value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        while value.hasPrefix("->") {
            value.removeFirst(2)
            value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return value
    }

    static func stripANSI(_ value: String) -> String {
        guard let regex = ansiRegex else {
            return value
        }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        return regex.stringByReplacingMatches(in: value, range: range, withTemplate: "")
    }

    private static func isMostlyProgressSymbols(_ value: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "#=-> .:%0123456789")
        let scalars = value.unicodeScalars.filter { !$0.properties.isWhitespace }
        guard !scalars.isEmpty else { return true }
        let progressCount = scalars.filter { allowed.contains($0) }.count
        return Double(progressCount) / Double(scalars.count) > 0.85
    }
}

struct HomebrewCleanupSummary: Equatable {
    let freedSizeText: String?
    let removedCount: Int

    var isEmpty: Bool {
        freedSizeText == nil && removedCount == 0
    }
}

enum HomebrewCleanupParser {
    private static let freedRegex = try? NSRegularExpression(
        pattern: #"(?:has freed|would free) approximately\s+([0-9]+(?:\.[0-9]+)?)\s*(bytes|TB|GB|MB|KB|B)\b"#,
        options: .caseInsensitive
    )

    static func parse(_ output: String) -> HomebrewCleanupSummary {
        let clean = HomebrewProgressParser.stripANSI(output)
            .replacingOccurrences(of: "\r", with: "\n")
        var freedSizeText: String?
        if let regex = freedRegex {
            let matches = regex.matches(in: clean, range: NSRange(clean.startIndex..<clean.endIndex, in: clean))
            if let match = matches.last,
               let amountRange = Range(match.range(at: 1), in: clean),
               let unitRange = Range(match.range(at: 2), in: clean) {
                let amount = String(clean[amountRange])
                let rawUnit = String(clean[unitRange])
                let unit = rawUnit.lowercased() == "bytes" ? "B" : rawUnit.uppercased()
                freedSizeText = "\(amount) \(unit)"
            }
        }

        var removedCount = 0
        for raw in clean.split(whereSeparator: \.isNewline) {
            var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            while line.hasPrefix("==>") {
                line = String(line.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if line.hasPrefix("Removing: ")
                || line.hasPrefix("Would remove: ")
                || line.hasPrefix("Would remove (broken link): ")
                || line.hasPrefix("Would remove (empty directory): ") {
                removedCount += 1
            } else if line.hasPrefix("Pruning ") || line.hasPrefix("Would prune ") || line.hasPrefix("Pruned ") {
                let count = firstInt(in: line) ?? 1
                removedCount += count
            } else if line.hasPrefix("Autoremoving ") || line.hasPrefix("Would autoremove ") {
                let count = firstInt(in: line) ?? 1
                removedCount += count
            }
        }
        return HomebrewCleanupSummary(freedSizeText: freedSizeText, removedCount: removedCount)
    }

    /// Parses a Homebrew decimal-SI size string (e.g. `"84.2 MB"`, `"7 KB"`) into bytes.
    static func parseBytes(_ text: String) -> UInt64? {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: \.isWhitespace)
        guard parts.count == 2, let value = Double(parts[0]), value.isFinite, value >= 0 else { return nil }
        let multiplier: Double
        switch parts[1].uppercased() {
        case "B", "BYTES": multiplier = 1
        case "KB": multiplier = 1_000
        case "MB": multiplier = 1_000_000
        case "GB": multiplier = 1_000_000_000
        case "TB": multiplier = 1_000_000_000_000
        default: return nil
        }
        return UInt64((value * multiplier).rounded())
    }

    /// Formats a byte count using Homebrew's decimal-SI units (`B`, `KB`, `MB`, `GB`, `TB`).
    static func formatBytes(_ bytes: UInt64) -> String {
        if bytes < 1_000 { return "\(bytes) B" }
        let units: [(Double, String)] = [
            (1_000_000_000_000, "TB"),
            (1_000_000_000, "GB"),
            (1_000_000, "MB"),
            (1_000, "KB"),
        ]
        for (divisor, unit) in units where Double(bytes) >= divisor {
            let scaled = Double(bytes) / divisor
            let rounded = (scaled * 10).rounded() / 10
            if rounded.truncatingRemainder(dividingBy: 1) == 0 {
                return "\(Int(rounded)) \(unit)"
            }
            return String(format: "%.1f %@", locale: Locale(identifier: "en_US_POSIX"), rounded, unit)
        }
        return "\(bytes) B"
    }

    /// Combines a parsed `brew cleanup` summary with additional reclaimed bytes
    /// and item counts that Homebrew omits from `--dry-run` / `disk_cleanup_size`
    /// (such as unreferenced files in `cache/downloads` and autoremoved formulae).
    static func combining(_ summary: HomebrewCleanupSummary,
                          additionalBytes: UInt64,
                          additionalCount: Int) -> HomebrewCleanupSummary {
        guard additionalBytes > 0 || additionalCount > 0 else { return summary }
        let baseBytes = summary.freedSizeText.flatMap(parseBytes) ?? 0
        let totalBytes = baseBytes &+ additionalBytes
        let sizeText = totalBytes > 0 ? formatBytes(totalBytes) : summary.freedSizeText
        return HomebrewCleanupSummary(freedSizeText: sizeText,
                                      removedCount: summary.removedCount + additionalCount)
    }

    /// Extracts formula names listed under `==> Would autoremove N unneeded formulae:`
    /// (or `==> Autoremoving ...:`), whose Cellar kegs are not included in Homebrew's
    /// `disk_cleanup_size` total.
    static func autoremoveFormulaNames(from output: String) -> [String] {
        let clean = HomebrewProgressParser.stripANSI(output)
            .replacingOccurrences(of: "\r", with: "\n")
        var collecting = false
        var names: [String] = []
        for raw in clean.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("==>") {
                let heading = trimmed.dropFirst(3).trimmingCharacters(in: .whitespacesAndNewlines)
                collecting = heading.hasPrefix("Would autoremove ") || heading.hasPrefix("Autoremoving ")
                continue
            }
            guard collecting else { continue }
            if trimmed.isEmpty
                || trimmed.hasPrefix("Removing:")
                || trimmed.hasPrefix("Would remove")
                || trimmed.hasPrefix("Pruning ")
                || trimmed.hasPrefix("Would prune ")
                || trimmed.hasPrefix("Pruned ")
                || trimmed.hasPrefix("Warning:")
                || trimmed.hasPrefix("Software built")
                || trimmed.hasPrefix("To restore")
                || trimmed.hasPrefix("Hide these") {
                collecting = false
                continue
            }
            if HomebrewCommandBuilder.isValidToken(trimmed) {
                names.append(trimmed)
            } else {
                collecting = false
            }
        }
        return names
    }

    /// Extracts filesystem paths explicitly listed on `Removing:` / `Would remove:` lines.
    static func listedRemovedPaths(from output: String) -> Set<String> {
        let clean = HomebrewProgressParser.stripANSI(output)
            .replacingOccurrences(of: "\r", with: "\n")
        let prefixes = [
            "Removing: ",
            "Would remove: ",
            "Would remove (broken link): ",
            "Would remove (empty directory): ",
        ]
        var paths = Set<String>()
        for raw in clean.split(whereSeparator: \.isNewline) {
            var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            while line.hasPrefix("==>") {
                line = String(line.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            for prefix in prefixes where line.hasPrefix(prefix) {
                var body = String(line.dropFirst(prefix.count))
                if let range = body.range(of: "... (", options: .backwards) {
                    body = String(body[..<range.lowerBound])
                } else if let range = body.range(of: " (", options: .backwards), body.hasSuffix(")") {
                    body = String(body[..<range.lowerBound])
                } else if body.hasSuffix("...") {
                    body = String(body.dropLast(3))
                }
                let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    paths.insert(URL(fileURLWithPath: trimmed).standardizedFileURL.path)
                }
                break
            }
        }
        return paths
    }

    private static func firstInt(in line: String) -> Int? {
        for token in line.split(separator: " ") {
            if let value = Int(token) { return value }
        }
        return nil
    }
}

/// Measures reclaimable Homebrew items that `brew cleanup --dry-run` omits from
/// its printed size total:
/// - Unreferenced entries in `<HOMEBREW_CACHE>/downloads` (skipped in dry-run
///   and deleted without updating `disk_cleanup_size` during real cleanup).
/// - Cellar kegs for formulae listed under `Would autoremove`.
enum HomebrewCleanupInspector {
    struct Entry: Equatable {
        let url: URL
        let bytes: UInt64
    }

    struct Snapshot: Equatable {
        let entries: [Entry]
        static let empty = Snapshot(entries: [])
        var totalBytes: UInt64 { entries.reduce(0) { $0 &+ $1.bytes } }
        var count: Int { entries.count }
    }

    static func cacheURL(environment: [String: String],
                         home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        if let raw = environment["HOMEBREW_CACHE"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !raw.isEmpty {
            return URL(fileURLWithPath: raw, isDirectory: true)
        }
        return home.appending(path: "Library/Caches/Homebrew", directoryHint: .isDirectory)
    }

    /// Mirrors Homebrew's `Cleanup#cleanup_unreferenced_downloads`: finds every
    /// entry in `<cache>/downloads` that is not targeted by a symlink in the
    /// standard Homebrew cache directories. A download still in progress is left
    /// out, as Homebrew leaves it alone while its lock is held.
    static func unreferencedDownloads(in cacheURL: URL, brewPath: String) -> Snapshot {
        let fm = FileManager.default
        let locks = prefix(of: brewPath).appending(path: "var/homebrew/locks", directoryHint: .isDirectory)
        let downloadsDir = cacheURL.appending(path: "downloads", directoryHint: .isDirectory)
        guard let downloadChildren = try? fm.contentsOfDirectory(at: downloadsDir,
                                                                 includingPropertiesForKeys: nil,
                                                                 options: []),
              !downloadChildren.isEmpty else {
            return .empty
        }

        var referenced = Set<String>()
        let shallowDirs = [
            cacheURL,
            cacheURL.appending(path: "Cask", directoryHint: .isDirectory),
            cacheURL.appending(path: "api/internal", directoryHint: .isDirectory),
            cacheURL.appending(path: "api/cask", directoryHint: .isDirectory),
            cacheURL.appending(path: "api/formula", directoryHint: .isDirectory),
            cacheURL.appending(path: "gh-actions-artifact", directoryHint: .isDirectory),
        ]
        for dir in shallowDirs {
            guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isSymbolicLinkKey], options: []) else {
                continue
            }
            for item in items {
                recordSymlinkTarget(of: item, into: &referenced, fm: fm)
            }
        }
        let apiSource = cacheURL.appending(path: "api-source", directoryHint: .isDirectory)
        if let enumerator = fm.enumerator(at: apiSource, includingPropertiesForKeys: [.isSymbolicLinkKey], options: []) {
            for case let item as URL in enumerator {
                recordSymlinkTarget(of: item, into: &referenced, fm: fm)
            }
        }

        var unreferenced: [Entry] = []
        for child in downloadChildren {
            let stdPath = child.standardizedFileURL.path
            let resolvedPath = child.resolvingSymlinksInPath().standardizedFileURL.path
            if referenced.contains(stdPath) || referenced.contains(resolvedPath) {
                continue
            }
            if child.pathExtension == "incomplete",
               isLocked(locks.appending(path: child.lastPathComponent + ".download.lock")) {
                continue
            }
            unreferenced.append(Entry(url: child, bytes: diskUsage(of: child, fm: fm)))
        }
        return Snapshot(entries: unreferenced)
    }

    /// Measures which entries from a pre-cleanup snapshot were deleted by `brew cleanup`.
    static func removed(from snapshot: Snapshot) -> (bytes: UInt64, count: Int) {
        let fm = FileManager.default
        var bytes: UInt64 = 0
        var count = 0
        for entry in snapshot.entries where !fm.fileExists(atPath: entry.url.path) {
            bytes &+= entry.bytes
            count += 1
        }
        return (bytes, count)
    }

    private static func prefix(of brewPath: String) -> URL {
        URL(fileURLWithPath: brewPath).deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Whether another process holds the lock file. This only asks: taking the
    /// lock, even for a moment, could make a running `brew` give up.
    static func isLocked(_ url: URL) -> Bool {
        let descriptor = open(url.path, O_RDONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }
        var lock = flock()
        lock.l_type = Int16(F_WRLCK)
        lock.l_whence = Int16(SEEK_SET)
        return fcntl(descriptor, F_GETLK, &lock) == 0 && lock.l_type != Int16(F_UNLCK)
    }

    /// Sums the disk usage of the kegs that go with the formulae listed under
    /// `Would autoremove`, apart from any already on a `Would remove:` line.
    /// Homebrew removes one keg for each formula and leaves other versions.
    static func autoremoveKegBytes(formulaNames: [String],
                                   brewPath: String,
                                   alreadyListedPaths: Set<String>) -> UInt64 {
        guard !formulaNames.isEmpty else { return 0 }
        let fm = FileManager.default
        let prefix = Self.prefix(of: brewPath)
        let cellar = prefix.appending(path: "Cellar", directoryHint: .isDirectory)
        var total: UInt64 = 0
        var seen = Set<String>()
        for raw in formulaNames {
            let name = URL(fileURLWithPath: raw).lastPathComponent
            guard !name.isEmpty, name != ".", name != "..", seen.insert(name).inserted else { continue }
            guard let keg = autoremovedKeg(of: name, prefix: prefix, cellar: cellar, fm: fm) else { continue }
            let listed = alreadyListedPaths.contains(keg.path)
                || alreadyListedPaths.contains(keg.deletingLastPathComponent().path)
            if !listed { total &+= diskUsage(of: keg, fm: fm) }
        }
        return total
    }

    /// Homebrew's `Formula#any_installed_keg`: the keg `opt` links to, or the
    /// latest version when there is no such link.
    private static func autoremovedKeg(of name: String, prefix: URL, cellar: URL, fm: FileManager) -> URL? {
        let opt = prefix.appending(path: "opt", directoryHint: .isDirectory)
        if let target = try? fm.destinationOfSymbolicLink(atPath: opt.appending(path: name).path) {
            let keg = (target.hasPrefix("/") ? URL(fileURLWithPath: target) : opt.appending(path: target)).standardizedFileURL
            if keg.deletingLastPathComponent().deletingLastPathComponent().path == cellar.standardizedFileURL.path,
               fm.fileExists(atPath: keg.path) {
                return keg
            }
        }
        let rack = cellar.appending(path: name, directoryHint: .isDirectory).standardizedFileURL
        let versions = (try? fm.contentsOfDirectory(at: rack, includingPropertiesForKeys: [.isDirectoryKey],
                                                    options: [.skipsHiddenFiles])) ?? []
        return versions
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
            .max { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedAscending }
            .map { rack.appending(path: $0.lastPathComponent, directoryHint: .isDirectory) }
    }

    private static func recordSymlinkTarget(of url: URL, into set: inout Set<String>, fm: FileManager) {
        guard let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]),
              values.isSymbolicLink == true,
              let dest = try? fm.destinationOfSymbolicLink(atPath: url.path) else {
            return
        }
        let target = dest.hasPrefix("/")
            ? URL(fileURLWithPath: dest)
            : url.deletingLastPathComponent().appending(path: dest)
        set.insert(target.standardizedFileURL.path)
        set.insert(target.resolvingSymlinksInPath().standardizedFileURL.path)
    }

    static func diskUsage(of url: URL, fm: FileManager = .default) -> UInt64 {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .fileResourceIdentifierKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        if values.isSymbolicLink == true {
            return UInt64(max(0, values.fileSize ?? 0))
        }
        if values.isRegularFile == true {
            return UInt64(max(0, values.fileSize ?? 0))
        }
        guard values.isDirectory == true,
              let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: []) else {
            return 0
        }
        var total: UInt64 = 0
        var seenIDs = Set<AnyHashable>()
        for case let item as URL in enumerator {
            guard let itemValues = try? item.resourceValues(forKeys: keys) else { continue }
            if itemValues.isDirectory == true || itemValues.isSymbolicLink == true { continue }
            guard itemValues.isRegularFile == true else { continue }
            if let fileID = itemValues.fileResourceIdentifier as? AnyHashable {
                guard seenIDs.insert(fileID).inserted else { continue }
            }
            total &+= UInt64(max(0, itemValues.fileSize ?? 0))
        }
        return total
    }
}

enum HomebrewParser {
    static func parseInfoJSON(_ data: Data) throws -> [HomebrewPackage] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        let formulae = (root["formulae"] as? [[String: Any]] ?? []).compactMap(parseFormula)
        let casks = (root["casks"] as? [[String: Any]] ?? []).compactMap(parseCask)
        return (formulae + casks).sorted { lhs, rhs in
            if lhs.kind != rhs.kind { return lhs.kind == .cask }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }
    }

    static func parseInfoCommandOutput(_ output: String) throws -> [HomebrewPackage] {
        let data = Data(output.utf8)
        do {
            return try parseInfoJSON(data)
        } catch {
            for json in balancedJSONObjects(in: output) {
                let jsonData = Data(json.utf8)
                guard isInfoJSONObject(jsonData) else { continue }
                if let packages = try? parseInfoJSON(jsonData) {
                    return packages
                }
            }
            throw error
        }
    }

    static func parseSearchOutput(_ output: String,
                                  kind: HomebrewPackageKind,
                                  installed: [HomebrewPackage]) -> [HomebrewPackage] {
        let installedByID = Dictionary(uniqueKeysWithValues: installed.map { ($0.id, $0) })
        var seen: Set<String> = []
        return output
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { HomebrewCommandBuilder.isValidToken($0) }
            .compactMap { token -> HomebrewPackage? in
                let id = "\(kind.rawValue):\(token)"
                guard seen.insert(id).inserted else { return nil }
                if let installedPackage = installedByID[id] { return installedPackage }
                return HomebrewPackage(kind: kind,
                                       name: token,
                                       displayName: token,
                                       desc: nil,
                                       installedVersion: nil,
                                       stableVersion: nil,
                                       homepage: nil)
            }
    }

    /// Installed casks with the app bundles they install, so a package token
    /// can be traced back to the app on disk.
    static func parseInstalledCaskRecords(_ output: String) throws -> [HomebrewCaskRecord] {
        for json in [output] + balancedJSONObjects(in: output) {
            let data = Data(json.utf8)
            guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let casks = root["casks"] as? [[String: Any]] else { continue }
            guard casks.allSatisfy({ ($0["installed"] as? String)?.isEmpty == false
                && $0["artifacts"] is [[String: Any]] }) else {
                throw HomebrewOwnershipError.unavailable
            }
            let records = casks.compactMap(parseCaskRecord)
            guard records.count == casks.count else { throw HomebrewOwnershipError.unavailable }
            return records
        }
        throw HomebrewOwnershipError.unavailable
    }

    private static func parseCaskRecord(_ item: [String: Any]) -> HomebrewCaskRecord? {
        guard let token = item["token"] as? String,
              HomebrewCommandBuilder.isValidToken(token) else { return nil }
        let displayName = (item["name"] as? [String])?.first(where: { !$0.isEmpty }) ?? token
        let installed = item["installed"] as? String
        var appFileNames: [String] = []
        var appPaths: [String] = []
        for artifact in (item["artifacts"] as? [Any] ?? []) {
            guard let entry = artifact as? [String: Any],
                  let apps = entry["app"] as? [Any] else { continue }
            // A package can rename the bundle it installs. Prefer that target
            // name, then keep the source name as a fallback for older output.
            var targets: [String] = []
            var sources: [String] = []
            if let target = entry["target"] as? String { targets.append(target) }
            for app in apps {
                if let source = app as? String {
                    sources.append(source)
                } else if let mapping = app as? [String: Any],
                          let target = mapping["target"] as? String {
                    targets.append(target)
                }
            }
            for candidate in targets.isEmpty ? sources : targets {
                let fileName = URL(fileURLWithPath: candidate).lastPathComponent
                if fileName.hasSuffix(".app"), !appFileNames.contains(fileName) {
                    appFileNames.append(fileName)
                }
            }
            for candidate in targets + sources where candidate.hasPrefix("/") {
                let path = URL(fileURLWithPath: candidate).standardizedFileURL.path
                if path.hasSuffix(".app"), !appPaths.contains(path) {
                    appPaths.append(path)
                }
            }
        }
        return HomebrewCaskRecord(token: token,
                                  displayName: displayName,
                                  installedVersion: installed?.isEmpty == false ? installed : nil,
                                  appFileNames: appFileNames,
                                  appPaths: appPaths)
    }

    static func parseOutdatedJSON(_ data: Data) throws -> [String: HomebrewPackageUpdate] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        let formulae = (root["formulae"] as? [[String: Any]] ?? [])
            .compactMap { parseOutdatedItem($0, kind: .formula) }
        let casks = (root["casks"] as? [[String: Any]] ?? [])
            .compactMap { parseOutdatedItem($0, kind: .cask) }
        return Dictionary(uniqueKeysWithValues: (formulae + casks).map { ($0.id, $0) })
    }

    static func parseOutdatedCommandOutput(_ output: String) throws -> [String: HomebrewPackageUpdate] {
        let data = Data(output.utf8)
        do {
            return try parseOutdatedJSON(data)
        } catch {
            for json in balancedJSONObjects(in: output) {
                let jsonData = Data(json.utf8)
                guard isOutdatedJSONObject(jsonData) else { continue }
                if let updates = try? parseOutdatedJSON(jsonData) {
                    return updates
                }
            }
            throw error
        }
    }

    private static func parseFormula(_ item: [String: Any]) -> HomebrewPackage? {
        guard let name = item["name"] as? String,
              HomebrewCommandBuilder.isValidToken(name) else { return nil }
        let fullName = item["full_name"] as? String
        let identifier = fullName.flatMap { fullName in
            HomebrewCommandBuilder.isValidToken(fullName) ? fullName : nil
        } ?? name
        let installed = item["installed"] as? [[String: Any]] ?? []
        let installedVersions = installed.compactMap { $0["version"] as? String }
        let stable = (item["versions"] as? [String: Any])?["stable"] as? String
        let onRequestFlags = installed.compactMap { $0["installed_on_request"] as? Bool }
        let requires = installed
            .flatMap { $0["runtime_dependencies"] as? [[String: Any]] ?? [] }
            .compactMap { $0["full_name"] as? String }
        return HomebrewPackage(kind: .formula,
                               name: identifier,
                               displayName: fullName ?? name,
                               desc: item["desc"] as? String,
                               installedVersion: installedVersions.isEmpty ? nil : installedVersions.joined(separator: ", "),
                               stableVersion: stable,
                               homepage: item["homepage"] as? String,
                               installedOnRequest: onRequestFlags.isEmpty ? nil : onRequestFlags.contains(true),
                               requires: requires)
    }

    private static func parseCask(_ item: [String: Any]) -> HomebrewPackage? {
        guard let token = item["token"] as? String,
              HomebrewCommandBuilder.isValidToken(token) else { return nil }
        let displayName: String
        if let names = item["name"] as? [String], let first = names.first, !first.isEmpty {
            displayName = first
        } else {
            displayName = token
        }
        let installed = item["installed"] as? String
        let dependsOn = item["depends_on"] as? [String: Any]
        return HomebrewPackage(kind: .cask,
                               name: token,
                               displayName: displayName,
                               desc: item["desc"] as? String,
                               installedVersion: installed?.isEmpty == false ? installed : nil,
                               stableVersion: item["version"] as? String,
                               homepage: item["homepage"] as? String,
                               requires: dependsOn?["formula"] as? [String] ?? [])
    }

    private static func parseOutdatedItem(_ item: [String: Any],
                                          kind: HomebrewPackageKind) -> HomebrewPackageUpdate? {
        guard let name = (item["name"] as? String) ?? (item["token"] as? String),
              HomebrewCommandBuilder.isValidToken(name),
              let currentVersion = item["current_version"] as? String,
              !currentVersion.isEmpty else { return nil }
        let installedVersions = (item["installed_versions"] as? [String]) ?? []
        return HomebrewPackageUpdate(kind: kind,
                                     name: name,
                                     installedVersions: installedVersions,
                                     currentVersion: currentVersion,
                                     isPinned: item["pinned"] as? Bool ?? false)
    }

    private static func isInfoJSONObject(_ data: Data) -> Bool {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        return root["formulae"] != nil || root["casks"] != nil
    }

    private static func isOutdatedJSONObject(_ data: Data) -> Bool {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        let formulae = root["formulae"] as? [[String: Any]]
        let casks = root["casks"] as? [[String: Any]]
        guard formulae != nil || casks != nil else { return false }
        let items = (formulae ?? []) + (casks ?? [])
        return items.isEmpty || items.contains { item in
            item["current_version"] != nil || item["installed_versions"] != nil
        }
    }

    private static func balancedJSONObjects(in output: String) -> [String] {
        var objects: [String] = []
        var start: String.Index?
        var depth = 0
        var inString = false
        var escaping = false

        var index = output.startIndex
        while index < output.endIndex {
            let character = output[index]

            if start == nil {
                if character == "{" {
                    start = index
                    depth = 1
                    inString = false
                    escaping = false
                }
                index = output.index(after: index)
                continue
            }

            if inString {
                if escaping {
                    escaping = false
                } else if character == "\\" {
                    escaping = true
                } else if character == "\"" {
                    inString = false
                }
            } else if character == "\"" {
                inString = true
            } else if character == "{" {
                depth += 1
            } else if character == "}" {
                depth -= 1
                if depth == 0, let objectStart = start {
                    let end = output.index(after: index)
                    objects.append(String(output[objectStart..<end]))
                    start = nil
                    depth = 0
                }
                if depth < 0 {
                    start = nil
                    depth = 0
                }
            }

            index = output.index(after: index)
        }

        return objects
    }
}
