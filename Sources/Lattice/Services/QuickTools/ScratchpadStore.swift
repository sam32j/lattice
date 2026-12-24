// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// A failed read must never authorize a later autosave or migration cleanup.
struct ScratchpadStore {
    let directoryURL: URL?
    let defaults: UserDefaults
    private(set) var lastSavedDocument: ScratchpadDocument?
    private var canSave = false

    init(directoryURL: URL?, defaults: UserDefaults) {
        self.directoryURL = directoryURL
        self.defaults = defaults
    }

    private enum Source { case file, preference, legacyFile, none }

    /// What is saved, wherever an earlier version kept it.
    private func read(defaultName: String) throws -> (document: ScratchpadDocument, source: Source) {
        guard let directoryURL else { throw CocoaError(.fileReadUnknown) }
        let legacyURL = directoryURL.appendingPathComponent("Scratchpad.txt")
        if let data = try Self.readIfPresent(at: directoryURL.appendingPathComponent("Scratchpad.json")) {
            return (try JSONDecoder().decode(ScratchpadDocument.self, from: data), .file)
        }
        if let preference = defaults.object(forKey: DefaultsKey.scratchpadDocument) {
            guard let data = preference as? Data else { throw CocoaError(.fileReadCorruptFile) }
            return (try JSONDecoder().decode(ScratchpadDocument.self, from: data), .preference)
        }
        if let data = try Self.readIfPresent(at: legacyURL) {
            guard let text = String(data: data, encoding: .utf8) else {
                throw CocoaError(.fileReadInapplicableStringEncoding)
            }
            let attributes = try FileManager.default.attributesOfItem(atPath: legacyURL.path)
            return (.initial(defaultName: defaultName, text: text,
                             modifiedAt: attributes[.modificationDate] as? Date), .legacyFile)
        }
        return (.initial(defaultName: defaultName), .none)
    }

    /// The notes as they are saved, to be looked at only: nothing is cleared,
    /// moved or written.
    func stored(defaultName: String) throws -> ScratchpadDocument {
        try read(defaultName: defaultName).document.sanitized(defaultName: defaultName)
    }

    mutating func load(defaultName: String,
                       retention: ScratchpadRetention,
                       now: Date) throws -> ScratchpadDocument {
        canSave = false
        lastSavedDocument = nil
        let (decoded, source) = try read(defaultName: defaultName)
        if source == .file { lastSavedDocument = decoded }

        var loaded = decoded.sanitized(defaultName: defaultName)
        loaded.applyRetention(retention, now: now)
        canSave = true
        if save(loaded) {
            defaults.removeObject(forKey: DefaultsKey.scratchpadDocument)
            if source == .legacyFile, let directoryURL {
                try? FileManager.default.removeItem(at: directoryURL.appendingPathComponent("Scratchpad.txt"))
            }
        }
        return loaded
    }

    @discardableResult
    mutating func save(_ document: ScratchpadDocument) -> Bool {
        guard canSave else { return false }
        if document == lastSavedDocument { return true }
        guard let directoryURL, let data = document.encoded() else { return false }
        let url = directoryURL.appendingPathComponent("Scratchpad.json")
        guard PrivateFileStore.createDirectory(at: directoryURL),
              PrivateFileStore.write(data, to: url),
              (try? Data(contentsOf: url)) == data else { return false }
        lastSavedDocument = document
        return true
    }

    private static func readIfPresent(at url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }
}
