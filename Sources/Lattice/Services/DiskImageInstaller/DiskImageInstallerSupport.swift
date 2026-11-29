// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

enum DiskImageInstallerSupport {
    static func imageURL(mountedAt mountURL: URL, hdiutilInfo: Data) -> URL? {
        guard let root = try? PropertyListSerialization.propertyList(from: hdiutilInfo,
                                                                    options: [],
                                                                    format: nil) as? [String: Any],
              let images = root["images"] as? [[String: Any]]
        else { return nil }

        let mountPath = normalizedPath(mountURL.path)
        let matches = images.compactMap { image -> String? in
            guard let path = image["image-path"] as? String,
                  path.hasPrefix("/"),
                  let entities = image["system-entities"] as? [[String: Any]],
                  entities.contains(where: {
                      guard let entityMount = $0["mount-point"] as? String else { return false }
                      return normalizedPath(entityMount) == mountPath
                  })
            else { return nil }
            return path
        }

        guard Set(matches).count == 1, let path = matches.first else { return nil }
        let url = URL(fileURLWithPath: path).standardizedFileURL
        guard url.pathExtension.caseInsensitiveCompare("dmg") == .orderedSame else { return nil }
        return url
    }

    /// The mount point `hdiutil attach -plist` reports for the image's volume.
    static func mountPoint(fromAttachPlist data: Data) -> URL? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else { return nil }
        return entities.lazy.compactMap { $0["mount-point"] as? String }.first.map { URL(fileURLWithPath: $0) }
    }

    /// The whole-disk device path `hdiutil attach -plist` reports for the attached image.
    static func devicePath(fromAttachPlist data: Data) -> String? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else { return nil }
        return wholeDiskDevicePath(from: entities)
    }

    /// The whole-disk device path (e.g. `/dev/disk4`) for the image mounted at
    /// `mountURL`, so `hdiutil detach` can unmount every partition and detach
    /// the virtual disk image instead of leaving a greyed-out disk in Disk Utility.
    static func devicePath(mountedAt mountURL: URL, hdiutilInfo: Data) -> String? {
        guard let root = try? PropertyListSerialization.propertyList(from: hdiutilInfo,
                                                                    options: [],
                                                                    format: nil) as? [String: Any],
              let images = root["images"] as? [[String: Any]]
        else { return nil }

        let mountPath = normalizedPath(mountURL.path)
        let matches = images.compactMap { image -> String? in
            guard let entities = image["system-entities"] as? [[String: Any]],
                  entities.contains(where: {
                      guard let entityMount = $0["mount-point"] as? String else { return false }
                      return normalizedPath(entityMount) == mountPath
                  })
            else { return nil }
            return wholeDiskDevicePath(from: entities)
        }

        guard Set(matches).count == 1 else { return nil }
        return matches.first
    }

    static func wholeDiskDevicePath(from entities: [[String: Any]]) -> String? {
        let entries = entities.compactMap { $0["dev-entry"] as? String }
            .filter { $0.hasPrefix("/dev/disk") }
        if let wholeDisk = entries.first(where: { isWholeDiskDevice($0) }) {
            return wholeDisk
        }
        return entries.first
    }

    private static func isWholeDiskDevice(_ path: String) -> Bool {
        guard path.hasPrefix("/dev/disk") else { return false }
        let suffix = path.dropFirst("/dev/disk".count)
        return !suffix.isEmpty && suffix.allSatisfy(\.isNumber)
    }

    static func applicationsDomain(useUserApplications: Bool) -> FileManager.SearchPathDomainMask {
        useUserApplications ? .userDomainMask : .localDomainMask
    }

    static func collisionDomains(
        useUserApplications: Bool
    ) -> [FileManager.SearchPathDomainMask] {
        useUserApplications ? [.localDomainMask, .userDomainMask] : [.localDomainMask]
    }

    static func destinationURLs(for appURL: URL, applicationsURLs: [URL]) -> [URL]? {
        guard !applicationsURLs.isEmpty else { return nil }
        let destinations = applicationsURLs.compactMap {
            destinationURL(for: appURL, applicationsURL: $0)
        }
        return destinations.count == applicationsURLs.count ? destinations : nil
    }

    static func collisionURLs(for appURL: URL,
                              useUserApplications: Bool,
                              fileManager fm: FileManager) -> [URL]? {
        var applicationsURLs: [URL] = []
        for domain in collisionDomains(useUserApplications: useUserApplications) {
            // Search-path URLs do not require the directory to exist or create it.
            guard let applicationsURL = fm.urls(for: .applicationDirectory, in: domain).first
            else { return nil }
            applicationsURLs.append(applicationsURL)
        }
        return destinationURLs(for: appURL, applicationsURLs: applicationsURLs)
    }

    static func destinationURL(for appURL: URL, applicationsURL: URL) -> URL? {
        let name = appURL.lastPathComponent
        guard appURL.pathExtension.caseInsensitiveCompare("app") == .orderedSame,
              !name.hasPrefix("."),
              !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else { return nil }

        let root = applicationsURL.standardizedFileURL
        let destination = root.appendingPathComponent(name, isDirectory: true).standardizedFileURL
        guard destination.deletingLastPathComponent() == root else { return nil }
        return destination
    }

    static func displayName(preferred: String?, appURL: URL) -> String {
        let fallback = appURL.deletingPathExtension().lastPathComponent
        let source = preferred?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? preferred! : fallback
        let words = source.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        let flattened = words.joined(separator: " ").unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) && !CharacterSet.illegalCharacters.contains($0)
        }
        let result = String(String.UnicodeScalarView(flattened).prefix(80))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? fallback : result
    }

    private static func normalizedPath(_ path: String) -> String {
        var existing = URL(fileURLWithPath: path).standardizedFileURL
        var missingComponents: [String] = []
        while existing.path != "/", !FileManager.default.fileExists(atPath: existing.path) {
            missingComponents.append(existing.lastPathComponent)
            existing.deleteLastPathComponent()
        }
        return missingComponents.reversed().reduce(existing.resolvingSymlinksInPath()) {
            $0.appendingPathComponent($1)
        }.path
    }
}
