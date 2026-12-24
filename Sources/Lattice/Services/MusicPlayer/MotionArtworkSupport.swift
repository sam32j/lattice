// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CoreGraphics
import Foundation

/// Reading Apple Music's public album pages for the moving covers some
/// albums have. Only parsing and checks live here, apart from any request.
enum MotionArtworkSupport {
    enum Shape: String, CaseIterable { case tall, square }

    struct Album: Equatable {
        let page: URL
        let name: String
        let artist: String
    }

    /// Each running copy of the app keeps its covers in a folder named after
    /// its process.
    static let folderPrefix = "io.github.sam32j.lattice.motion-artwork-"

    /// The folders of copies that no longer run. Two builds can run at once,
    /// and neither may take the other's covers away.
    static func abandonedFolders(among names: [String], isRunning: (Int32) -> Bool) -> [String] {
        names.filter { name in
            guard name.hasPrefix(folderPrefix), let process = Int32(name.dropFirst(folderPrefix.count)), process > 0 else { return false }
            return !isRunning(process)
        }
    }

    static let maximumSearchBytes = 512 * 1024
    static let maximumPageBytes = 3 * 1024 * 1024
    static let maximumPlaylistBytes = 512 * 1024
    static let maximumVideoBytes = 24 * 1024 * 1024

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: DefaultsKey.musicMotionArtwork)
    }

    // MARK: Search

    /// Only a song with an album has a moving cover to look for, which also
    /// keeps the titles of videos and calls from ever leaving the Mac. The
    /// search for albums misses many the catalog has; with `title` the album
    /// is looked for through the song instead.
    static func searchURL(artist: String, album: String, title: String? = nil, country: String) -> URL? {
        let singer = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let record = album.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !singer.isEmpty, !record.isEmpty else { return nil }
        let song = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        if title != nil, song?.isEmpty != false { return nil }
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: String([singer, song, record].compactMap { $0 }.joined(separator: " ").prefix(200))),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: song == nil ? "album" : "song"),
            URLQueryItem(name: "limit", value: "12"),
            URLQueryItem(name: "country", value: country.count == 2 ? country.uppercased() : "US"),
        ]
        return components?.url
    }

    /// Letters and digits only, without accents, bracketed notes or "feat."
    static func normalized(_ text: String) -> String {
        var value = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        value = value.replacingOccurrences(of: #"\s*[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression)
        value = value.replacingOccurrences(of: #"\s+-\s+(single|ep)$"#, with: "", options: .regularExpression)
        value = value.replacingOccurrences(of: #"\s+(feat|ft)\.?\s.*$"#, with: "", options: .regularExpression)
        let kept = value.unicodeScalars.filter(CharacterSet.alphanumerics.contains)
        return String(String.UnicodeScalarView(kept)).lowercased()
    }

    private static func sameArtist(_ a: String, _ b: String) -> Bool {
        let x = normalized(a), y = normalized(b)
        return !x.isEmpty && !y.isEmpty && (x == y || (min(x.count, y.count) >= 3 && (x.contains(y) || y.contains(x))))
    }

    /// The albums worth opening for this song, best first. Artist and album
    /// must both match: a stranger's cover is worse than a still one.
    static func albums(in data: Data, artist: String, album: String) -> [Album] {
        let record = normalized(album)
        guard data.count <= maximumSearchBytes, !record.isEmpty,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { return [] }
        var ranked: [(rank: Int, album: Album)] = []
        for result in results {
            guard let link = result["collectionViewUrl"] as? String, let page = pageURL(link),
                  let name = result["collectionName"] as? String,
                  let singer = result["artistName"] as? String, sameArtist(singer, artist) else { continue }
            let found = normalized(name)
            let rank: Int
            if found == record { rank = 0 }
            // A deluxe edition shares its album's cover and its name's start.
            else if min(found.count, record.count) >= 4, found.hasPrefix(record) || record.hasPrefix(found) { rank = 1 }
            else { continue }
            guard !ranked.contains(where: { $0.album.page == page }) else { continue }
            ranked.append((rank, Album(page: page, name: name, artist: singer)))
        }
        return ranked.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
            .prefix(3).map(\.element.album)
    }

    // MARK: Hosts

    /// The album's page without the song and tracking parameters.
    static func pageURL(_ link: String) -> URL? {
        guard var components = URLComponents(string: link), components.scheme == "https",
              components.host == "music.apple.com" else { return nil }
        components.query = nil
        components.fragment = nil
        return components.url
    }

    static func isPage(_ url: URL?) -> Bool { url?.scheme == "https" && url?.host == "music.apple.com" }
    static func isSearch(_ url: URL?) -> Bool { url?.scheme == "https" && url?.host == "itunes.apple.com" }
    static func isVideo(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", let host = url.host else { return false }
        return host == "mvod.itunes.apple.com"
    }

    // MARK: Page

    /// The playlists of the album's moving covers, from the data the page
    /// carries for its own player.
    static func playlists(inPage html: String) -> [Shape: URL] {
        guard let marker = html.range(of: #"id="serialized-server-data""#),
              let open = html.range(of: ">", range: marker.upperBound..<html.endIndex),
              let close = html.range(of: "</script>", range: open.upperBound..<html.endIndex),
              let data = String(html[open.upperBound..<close.lowerBound]).data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) else { return [:] }
        var found: [Shape: URL] = [:]
        // The header of the page comes first in it, before any other album
        // the page suggests, so the first moving cover is this album's own.
        guard let header = headerItem(in: root) else { return [:] }
        if let link = video(in: header["tallVideoArtwork"], key: "motionDetailTall") { found[.tall] = link }
        if let link = video(in: header["videoArtwork"], key: "motionDetailSquare") { found[.square] = link }
        return found
    }

    private static func headerItem(in root: Any) -> [String: Any]? {
        let list = (root as? [[String: Any]]) ?? ((root as? [String: Any])?["data"] as? [[String: Any]]) ?? []
        guard let page = (list.first?["data"] as? [String: Any]),
              let sections = page["sections"] as? [[String: Any]],
              let items = sections.first?["items"] as? [[String: Any]] else { return nil }
        return items.first
    }

    private static func video(in value: Any?, key: String) -> URL? {
        guard let holder = value as? [String: Any], let dictionary = holder["dictionary"] as? [String: Any],
              let motion = dictionary[key] as? [String: Any], let link = motion["video"] as? String,
              let url = URL(string: link), isVideo(url), url.pathExtension == "m3u8" else { return nil }
        return url
    }

    // MARK: Playlists

    struct Variant: Equatable {
        let url: URL
        let size: CGSize
        let bandwidth: Int
        let hevc: Bool
    }

    static func variants(inMaster text: String, base: URL) -> [Variant] {
        var variants: [Variant] = []
        var pending: String?
        for line in text.split(whereSeparator: \.isNewline).map(String.init) {
            if line.hasPrefix("#EXT-X-STREAM-INF:") { pending = line; continue }
            guard let info = pending, !line.hasPrefix("#") else { continue }
            pending = nil
            guard let url = URL(string: line, relativeTo: base)?.absoluteURL, isVideo(url),
                  let resolution = attribute("RESOLUTION", in: info)?.split(separator: "x"), resolution.count == 2,
                  let width = Double(resolution[0]), let height = Double(resolution[1]), width > 0, height > 0 else { continue }
            let bandwidth = Int(attribute("AVERAGE-BANDWIDTH", in: info) ?? attribute("BANDWIDTH", in: info) ?? "") ?? 0
            let codecs = attribute("CODECS", in: info) ?? ""
            // HDR streams would light the cover past everything around it.
            if let range = attribute("VIDEO-RANGE", in: info), range != "SDR" { continue }
            variants.append(Variant(url: url, size: CGSize(width: width, height: height), bandwidth: bandwidth,
                                    hevc: codecs.contains("hvc1") || codecs.contains("hev1")))
        }
        return variants
    }

    /// Sharp enough for the cover on a Retina display and no larger: the
    /// smallest that covers `width`, or the largest there is.
    static func variant(from variants: [Variant], width: CGFloat) -> Variant? {
        let enough = variants.filter { $0.size.width >= width }
        guard !enough.isEmpty else {
            return variants.max { ($0.size.width, Double(-$0.bandwidth)) < ($1.size.width, Double(-$1.bandwidth)) }
        }
        let narrowest = enough.map(\.size.width).min() ?? 0
        // Between streams of one size, the newer codec takes less to fetch.
        return enough.filter { $0.size.width == narrowest }
            .min { ($0.hevc ? 0 : 1, $0.bandwidth) < ($1.hevc ? 0 : 1, $1.bandwidth) }
    }

    /// The one file a cover's stream is cut from, byte range by byte range.
    /// Fetched whole, it loops from disk with no further request. A stream in
    /// separate pieces is left alone.
    static func file(inMedia text: String, base: URL) -> URL? {
        var names: Set<String> = []
        for line in text.split(whereSeparator: \.isNewline).map(String.init) {
            if line.hasPrefix("#EXT-X-KEY"), attribute("METHOD", in: line) != "NONE" { return nil }
            if line.hasPrefix("#EXT-X-MAP:"), let name = attribute("URI", in: line) { names.insert(name) }
            else if !line.hasPrefix("#") { names.insert(line) }
        }
        guard names.count == 1, let name = names.first,
              let url = URL(string: name, relativeTo: base)?.absoluteURL,
              isVideo(url), url.pathExtension == "mp4" else { return nil }
        return url
    }

    /// One attribute of a playlist tag, with or without quotes.
    static func attribute(_ name: String, in line: String) -> String? {
        guard let start = line.range(of: "(^|[:,])\(name)=", options: .regularExpression) else { return nil }
        let rest = line[start.upperBound...]
        if rest.first == "\"" { return rest.dropFirst().split(separator: "\"", omittingEmptySubsequences: false).first.map(String.init) }
        return rest.split(separator: ",", omittingEmptySubsequences: false).first.map(String.init)
    }
}
