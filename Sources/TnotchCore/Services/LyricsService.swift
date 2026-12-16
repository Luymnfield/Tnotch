import CryptoKit
import Foundation

public struct LyricWord: Equatable, Sendable {
    public let text: String
    public let startTime: TimeInterval
    public let endTime: TimeInterval

    public init(text: String, startTime: TimeInterval, endTime: TimeInterval) {
        self.text = text
        self.startTime = startTime
        self.endTime = max(startTime, endTime)
    }
}

public struct LyricLine: Identifiable, Equatable, Sendable {
    public let id: String
    public let time: TimeInterval
    public let text: String
    public let words: [LyricWord]

    public var isInstrumental: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(id: String? = nil, time: TimeInterval, text: String, words: [LyricWord] = []) {
        self.time = time
        self.text = text
        self.words = words
        self.id = id ?? "\(Int((time * 1000).rounded()))-\(text.prefix(16))"
    }
}

public enum LRCParser {
    /// Parses standard `[mm:ss.xx]` LRC and enhanced word-by-word `<mm:ss.xx>` LRC tags.
    public static func parse(_ raw: String) -> [LyricLine] {
        var parsed: [LyricLine] = []

        raw.enumerateLines { line, _ in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }

            // Collect all leading [mm:ss.xx] timestamps on this line
            var remaining = trimmed[...]
            var timestamps: [TimeInterval] = []

            while remaining.hasPrefix("["), let closeIdx = remaining.firstIndex(of: "]") {
                let tag = remaining[remaining.index(after: remaining.startIndex)..<closeIdx]
                if let t = parseTimestamp(String(tag)) {
                    timestamps.append(t)
                    remaining = remaining[remaining.index(after: closeIdx)...]
                } else {
                    // Metadata tag like [ar:...], skip entire line if no timestamps found yet
                    if timestamps.isEmpty { return }
                    break
                }
            }

            guard !timestamps.isEmpty else { return }
            let body = String(remaining).trimmingCharacters(in: .whitespaces)

            for ts in timestamps {
                let (plain, words) = parseWordTags(body, lineStart: ts)
                parsed.append(LyricLine(time: ts, text: plain, words: words))
            }
        }

        let sorted = parsed.sorted { $0.time < $1.time }
        // Populate word endTimes if enhanced tags existed
        return sorted.enumerated().map { idx, line in
            let nextLineTime = (idx + 1 < sorted.count) ? sorted[idx + 1].time : (line.time + 5.0)
            guard !line.words.isEmpty else { return line }
            var adjusted: [LyricWord] = []
            for wIdx in line.words.indices {
                let w = line.words[wIdx]
                let end = (wIdx + 1 < line.words.count) ? line.words[wIdx + 1].startTime : nextLineTime
                adjusted.append(LyricWord(text: w.text, startTime: w.startTime, endTime: max(w.startTime + 0.08, end)))
            }
            return LyricLine(id: line.id, time: line.time, text: line.text, words: adjusted)
        }
    }

    /// Parses plain unsynced lyrics into evenly spaced pseudo-lines so lyrics remain readable.
    public static func parsePlain(_ raw: String, duration: TimeInterval) -> [LyricLine] {
        let rows = raw
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !rows.isEmpty else { return [] }
        let safeDuration = max(Double(rows.count) * 2.5, duration)
        let step = safeDuration / Double(rows.count)
        return rows.enumerated().map { idx, text in
            LyricLine(time: Double(idx) * step, text: text)
        }
    }

    public static func parseTimestamp(_ raw: String) -> TimeInterval? {
        let parts = raw.split(separator: ":")
        guard parts.count == 2,
              let mins = Double(parts[0]),
              let secs = Double(parts[1].replacingOccurrences(of: ",", with: ".")) else {
            return nil
        }
        return max(0, mins * 60.0 + secs)
    }

    private static func parseWordTags(_ body: String, lineStart: TimeInterval) -> (plain: String, words: [LyricWord]) {
        guard body.contains("<"), body.contains(">") else {
            return (body, [])
        }
        var plain = ""
        var words: [LyricWord] = []
        var scanner = body[...]
        var currentTime = lineStart

        while let open = scanner.firstIndex(of: "<"), let close = scanner[open...].firstIndex(of: ">") {
            let prefixText = String(scanner[..<open])
            if !prefixText.isEmpty {
                plain += prefixText
                words.append(LyricWord(text: prefixText, startTime: currentTime, endTime: currentTime + 0.4))
            }
            let tag = String(scanner[scanner.index(after: open)..<close])
            if let t = parseTimestamp(tag) {
                currentTime = t
            }
            scanner = scanner[scanner.index(after: close)...]
        }

        let tail = String(scanner)
        if !tail.isEmpty {
            plain += tail
            words.append(LyricWord(text: tail, startTime: currentTime, endTime: currentTime + 0.5))
        }
        return (plain.trimmingCharacters(in: .whitespaces), words)
    }
}

public enum LyricsSourceKind: String, Sendable {
    case embedded = "Track"
    case lrclib = "LRCLIB"
    case netease = "NetEase"
    case cached = "Cache"
    case none = "None"
}

@MainActor
public final class LyricsService: ObservableObject {
    @Published public private(set) var lines: [LyricLine] = []
    @Published public private(set) var source: LyricsSourceKind = .none
    @Published public private(set) var isLoading = false

    private var currentKey = ""
    private let cacheDirectory: URL
    private let maxCacheBytes: Int64 = 50 * 1024 * 1024
    private let isDemo: Bool

    public init(cacheDirectory: URL? = nil, isDemo: Bool = false) {
        self.isDemo = isDemo
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            self.cacheDirectory = appSupport.appendingPathComponent("Tnotch/lyrics-cache", isDirectory: true)
        }
    }

    public static func demo() -> LyricsService {
        let svc = LyricsService(isDemo: true)
        svc.source = .lrclib
        svc.lines = [
            LyricLine(time: 82, text: "Waiting in a car, waiting for a ride in the dark"),
            LyricLine(time: 90, text: "The night city grows, look and see her eyes, they glow", words: [
                LyricWord(text: "The night ", startTime: 90.0, endTime: 91.2),
                LyricWord(text: "city grows, ", startTime: 91.2, endTime: 93.1),
                LyricWord(text: "look and see ", startTime: 93.1, endTime: 94.6),
                LyricWord(text: "her eyes, they glow", startTime: 94.6, endTime: 97.5)
            ]),
            LyricLine(time: 98, text: "Waiting in a car, waiting for the right time"),
            LyricLine(time: 105, text: "Waiting in a car, waiting for the right time")
        ]
        return svc
    }

    public func clear() {
        currentKey = ""
        lines = []
        source = .none
    }

    public func activeLineIndex(at elapsed: TimeInterval) -> Int? {
        guard !lines.isEmpty else { return nil }
        var matched: Int?
        for (idx, line) in lines.enumerated() {
            if line.time <= elapsed + 0.12 {
                matched = idx
            } else {
                break
            }
        }
        return matched
    }

    public func lineSweepProgress(lineIndex: Int, at elapsed: TimeInterval) -> Double {
        guard lineIndex >= 0, lineIndex < lines.count else { return 0 }
        let line = lines[lineIndex]
        if let firstWord = line.words.first, let lastWord = line.words.last {
            let span = max(0.2, lastWord.endTime - firstWord.startTime)
            return max(0, min(1, (elapsed - firstWord.startTime) / span))
        }
        let nextTime = (lineIndex + 1 < lines.count) ? lines[lineIndex + 1].time : (line.time + 4.5)
        let span = max(0.4, nextTime - line.time)
        return max(0, min(1, (elapsed - line.time) / span))
    }

    public func clearCache() {
        try? FileManager.default.removeItem(at: cacheDirectory)
    }

    public func loadLyrics(
        title: String,
        artist: String,
        album: String,
        duration: TimeInterval,
        embeddedLyrics: String? = nil,
        allowNetEaseFallback: Bool = true
    ) {
        guard !isDemo else { return }
        let key = "\(title)|\(artist)|\(Int(duration.rounded()))"
        guard !title.isEmpty, key != currentKey else { return }
        currentKey = key

        // 1. Embedded track lyrics take precedence
        if let embedded = embeddedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !embedded.isEmpty {
            let lrc = LRCParser.parse(embedded)
            if !lrc.isEmpty {
                lines = lrc
                source = .embedded
                return
            }
            let plain = LRCParser.parsePlain(embedded, duration: duration)
            if !plain.isEmpty {
                lines = plain
                source = .embedded
                return
            }
        }

        // 2. Local 50 MB LRU disk cache
        if let cached = readCachedLyrics(forKey: key) {
            let parsed = LRCParser.parse(cached)
            if !parsed.isEmpty {
                lines = parsed
                source = .cached
                return
            }
        }

        isLoading = true
        lines = []
        source = .none
        let cacheDir = cacheDirectory
        let maxBytes = maxCacheBytes

        Task.detached(priority: .utility) {
            // 3. LRCLIB lookup
            if let lrcText = await Self.fetchFromLRCLIB(title: title, artist: artist, album: album, duration: duration) {
                let parsed = LRCParser.parse(lrcText)
                if !parsed.isEmpty {
                    Self.writeCachedLyrics(lrcText, forKey: key, directory: cacheDir, maxBytes: maxBytes)
                    await MainActor.run {
                        guard self.currentKey == key else { return }
                        self.lines = parsed
                        self.source = .lrclib
                        self.isLoading = false
                    }
                    return
                }
            }

            // 4. NetEase Cloud Music fallback
            if allowNetEaseFallback,
               let neText = await Self.fetchFromNetEase(title: title, artist: artist, duration: duration) {
                let parsed = LRCParser.parse(neText)
                if !parsed.isEmpty {
                    Self.writeCachedLyrics(neText, forKey: key, directory: cacheDir, maxBytes: maxBytes)
                    await MainActor.run {
                        guard self.currentKey == key else { return }
                        self.lines = parsed
                        self.source = .netease
                        self.isLoading = false
                    }
                    return
                }
            }

            await MainActor.run {
                guard self.currentKey == key else { return }
                self.isLoading = false
            }
        }
    }

    // MARK: - Network Fetchers

    nonisolated private static func fetchFromLRCLIB(title: String, artist: String, album: String, duration: TimeInterval) async -> String? {
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if !album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        if duration > 1 {
            items.append(URLQueryItem(name: "duration", value: "\(Int(duration.rounded()))"))
        }
        comps?.queryItems = items
        guard let url = comps?.url else { return nil }

        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        req.setValue("Tnotch/1.0", forHTTPHeaderField: "User-Agent")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if let synced = json["syncedLyrics"] as? String, !synced.isEmpty {
            return synced
        }
        return nil
    }

    nonisolated private static func fetchFromNetEase(title: String, artist: String, duration: TimeInterval) async -> String? {
        var searchComps = URLComponents(string: "https://music.163.com/api/search/get")
        searchComps?.queryItems = [
            URLQueryItem(name: "s", value: "\(title) \(artist)"),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let searchURL = searchComps?.url else { return nil }
        var searchReq = URLRequest(url: searchURL)
        searchReq.timeoutInterval = 6
        searchReq.setValue("https://music.163.com", forHTTPHeaderField: "Referer")

        guard let (sData, _) = try? await URLSession.shared.data(for: searchReq),
              let sObj = try? JSONSerialization.jsonObject(with: sData) as? [String: Any],
              let result = sObj["result"] as? [String: Any],
              let songs = result["songs"] as? [[String: Any]] else {
            return nil
        }

        // Match closest duration if available
        let targetMs = duration * 1000.0
        let chosen = songs.min { a, b in
            let da = abs(Double((a["duration"] as? Int) ?? 0) - targetMs)
            let db = abs(Double((b["duration"] as? Int) ?? 0) - targetMs)
            return da < db
        } ?? songs.first

        guard let songID = chosen?["id"] as? Int else { return nil }

        var lyricComps = URLComponents(string: "https://music.163.com/api/song/lyric")
        lyricComps?.queryItems = [
            URLQueryItem(name: "id", value: "\(songID)"),
            URLQueryItem(name: "lv", value: "-1"),
            URLQueryItem(name: "yv", value: "-1")
        ]
        guard let lyricURL = lyricComps?.url else { return nil }
        var lyricReq = URLRequest(url: lyricURL)
        lyricReq.timeoutInterval = 6
        lyricReq.setValue("https://music.163.com", forHTTPHeaderField: "Referer")

        guard let (lData, _) = try? await URLSession.shared.data(for: lyricReq),
              let lObj = try? JSONSerialization.jsonObject(with: lData) as? [String: Any] else {
            return nil
        }

        if let yrc = lObj["yrc"] as? [String: Any], let yText = yrc["lyric"] as? String, !yText.isEmpty, yText.contains("[") {
            return yText
        }
        if let lrc = lObj["lrc"] as? [String: Any], let text = lrc["lyric"] as? String, !text.isEmpty {
            return text
        }
        return nil
    }

    // MARK: - 50 MB LRU Disk Cache

    nonisolated private static func cacheFileURL(forKey key: String, directory: URL) -> URL {
        let hash = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent("\(hash).lrc")
    }

    private func readCachedLyrics(forKey key: String) -> String? {
        let url = Self.cacheFileURL(forKey: key, directory: cacheDirectory)
        guard FileManager.default.fileExists(atPath: url.path),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return text
    }

    nonisolated private static func writeCachedLyrics(_ text: String, forKey key: String, directory: URL, maxBytes: Int64) {
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = cacheFileURL(forKey: key, directory: directory)
        try? text.write(to: url, atomically: true, encoding: .utf8)
        pruneCacheIfNeeded(directory: directory, maxBytes: maxBytes)
    }

    nonisolated private static func pruneCacheIfNeeded(directory: URL, maxBytes: Int64) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        var entries: [(url: URL, size: Int64, mod: Date)] = []
        var totalSize: Int64 = 0
        for file in files {
            let vals = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let sz = Int64(vals?.fileSize ?? 0)
            let mod = vals?.contentModificationDate ?? .distantPast
            entries.append((file, sz, mod))
            totalSize += sz
        }

        guard totalSize > maxBytes else { return }
        for entry in entries.sorted(by: { $0.mod < $1.mod }) {
            try? fm.removeItem(at: entry.url)
            totalSize -= entry.size
            if totalSize <= maxBytes { break }
        }
    }
}
