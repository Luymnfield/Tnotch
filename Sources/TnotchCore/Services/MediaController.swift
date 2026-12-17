import AVFoundation
import AppKit
import CoreGraphics
import Foundation

public enum MediaPlayerSource: String, CaseIterable, Codable, Identifiable, Sendable {
    case appleMusic = "Apple Music"
    case spotify = "Spotify"
    case neteaseMusic = "NetEase Cloud Music"
    case qqMusic = "QQ Music"
    case tidal = "TIDAL"
    case youtubeMusic = "YouTube Music"
    case amazonMusic = "Amazon Music"
    case cider = "Cider"
    case none = "No Player Active"

    public var id: String { rawValue }

    public var bundleIdentifiers: [String] {
        switch self {
        case .appleMusic: return ["com.apple.Music"]
        case .spotify: return ["com.spotify.client"]
        case .neteaseMusic: return ["com.netease.163music"]
        case .qqMusic: return ["com.tencent.QQMusicMac"]
        case .tidal: return ["com.tidal.desktop"]
        case .youtubeMusic: return ["com.github.th-ch.youtube-music", "app.ytmdesktop.electron"]
        case .amazonMusic: return ["com.amazon.music"]
        case .cider: return ["sh.cider.electron", "org.cider.Cider"]
        case .none: return []
        }
    }

    public var supportsHeart: Bool {
        switch self {
        case .appleMusic, .spotify, .cider: return true
        default: return false
        }
    }
}

public enum MediaSourcePreference: String, CaseIterable, Codable, Identifiable, Sendable {
    case auto = "Automatic"
    case appleMusic = "Apple Music"
    case spotify = "Spotify"
    case neteaseMusic = "NetEase Cloud Music"
    case qqMusic = "QQ Music"
    case tidal = "TIDAL"
    case youtubeMusic = "YouTube Music"
    case amazonMusic = "Amazon Music"
    case cider = "Cider"

    public var id: String { rawValue }
}

public struct AirPlayRouteItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public var isSelected: Bool
    public let kindSymbol: String

    public init(id: String, name: String, isSelected: Bool, kindSymbol: String = "airplayaudio") {
        self.id = id
        self.name = name
        self.isSelected = isSelected
        self.kindSymbol = kindSymbol
    }
}

public struct MediaPlaybackState: Sendable, Equatable {
    public var source: MediaPlayerSource
    public var isPlaying: Bool
    public var title: String
    public var artist: String
    public var album: String
    public var elapsedSeconds: Double
    public var durationSeconds: Double
    public var isFavorited: Bool
    public var artworkData: Data?
    public var embeddedLyrics: String?

    public var hasTrack: Bool {
        source != .none && !title.isEmpty
    }

    public var progress: Double {
        guard durationSeconds > 0 else { return 0 }
        return max(0, min(1, elapsedSeconds / durationSeconds))
    }

    public init(
        source: MediaPlayerSource = .none,
        isPlaying: Bool = false,
        title: String = "",
        artist: String = "",
        album: String = "",
        elapsedSeconds: Double = 0,
        durationSeconds: Double = 0,
        isFavorited: Bool = false,
        artworkData: Data? = nil,
        embeddedLyrics: String? = nil
    ) {
        self.source = source
        self.isPlaying = isPlaying
        self.title = title
        self.artist = artist
        self.album = album
        self.elapsedSeconds = elapsedSeconds
        self.durationSeconds = durationSeconds
        self.isFavorited = isFavorited
        self.artworkData = artworkData
        self.embeddedLyrics = embeddedLyrics
    }

    public static func samplePlaying() -> MediaPlaybackState {
        MediaPlaybackState(
            source: .appleMusic,
            isPlaying: true,
            title: "Midnight City (Studio Mix)",
            artist: "M83",
            album: "Hurry Up, We're Dreaming",
            elapsedSeconds: 94,
            durationSeconds: 243,
            isFavorited: true,
            artworkData: nil
        )
    }
}

@MainActor
public final class MediaController: ObservableObject {
    @Published public private(set) var state: MediaPlaybackState
    @Published public private(set) var airPlayRoutes: [AirPlayRouteItem] = []

    public let lyricsService: LyricsService
    public var sourcePreference: MediaSourcePreference = .auto
    public var ciderAPIToken: String = ""
    public var allowNetEaseLyricsFallback: Bool = true

    private var pollTimer: Timer?
    private var isQuerying = false
    private var lastTrackKey = ""
    private var lastSeekTimestamp: Date?
    private let isDemo: Bool

    public init(
        state: MediaPlaybackState = MediaPlaybackState(),
        lyricsService: LyricsService? = nil,
        isDemo: Bool = false
    ) {
        self.state = state
        self.lyricsService = lyricsService ?? LyricsService()
        self.isDemo = isDemo
    }

    public static func demo() -> MediaController {
        MediaController(state: .samplePlaying(), lyricsService: .demo(), isDemo: true)
    }

    public func start(interval: TimeInterval = 1.5) {
        stop()
        refresh()
        pollTimer = Timer.scheduledTimer(withTimeInterval: max(1.0, interval), repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    public func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    public func refresh() {
        guard !isQuerying else { return }
        let runningBundles = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let pref = sourcePreference
        let token = ciderAPIToken

        let activeCandidates = MediaPlayerSource.allCases.filter { src in
            src != .none && src.bundleIdentifiers.contains(where: { runningBundles.contains($0) })
        }

        guard !activeCandidates.isEmpty else {
            if state.source != .none {
                state = MediaPlaybackState()
                lastTrackKey = ""
                lyricsService.clear()
            }
            return
        }

        isQuerying = true
        let currentArtwork = state.artworkData
        let currentLyrics = state.embeddedLyrics
        let currentKey = lastTrackKey
        let recentSeek = lastSeekTimestamp.map { Date().timeIntervalSince($0) < 1.8 } ?? false
        let currentElapsed = state.elapsedSeconds

        Task.detached(priority: .utility) {
            let fetchedSnapshot = await Self.fetchPlaybackState(
                preference: pref,
                runningBundles: runningBundles,
                ciderToken: token,
                cachedTrackKey: currentKey,
                cachedArtwork: currentArtwork,
                cachedEmbeddedLyrics: currentLyrics
            )
            await MainActor.run {
                var resolved = fetchedSnapshot
                if recentSeek && resolved.title == self.state.title {
                    resolved.elapsedSeconds = currentElapsed
                }
                self.state = resolved
                let newKey = "\(resolved.source.rawValue)|\(resolved.title)|\(resolved.artist)|\(resolved.album)"
                if newKey != self.lastTrackKey {
                    self.lastTrackKey = newKey
                    if resolved.hasTrack {
                        self.lyricsService.loadLyrics(
                            title: resolved.title,
                            artist: resolved.artist,
                            album: resolved.album,
                            duration: resolved.durationSeconds,
                            embeddedLyrics: resolved.embeddedLyrics,
                            allowNetEaseFallback: self.allowNetEaseLyricsFallback
                        )
                    } else {
                        self.lyricsService.clear()
                    }
                }
                self.isQuerying = false
            }
        }
    }

    public func togglePlayPause() {
        sendCommand(action: "playpause")
    }

    public func nextTrack() {
        sendCommand(action: "next track")
    }

    public func previousTrack() {
        sendCommand(action: "previous track")
    }

    public func seek(by deltaSeconds: Double) {
        let next = max(0, min(state.durationSeconds, state.elapsedSeconds + deltaSeconds))
        seek(to: next)
    }

    public func seek(to seconds: Double) {
        guard state.hasTrack else { return }
        let clamped = max(0, min(state.durationSeconds, seconds))
        state.elapsedSeconds = clamped
        lastSeekTimestamp = Date()

        let src = state.source
        let token = ciderAPIToken
        Task.detached(priority: .userInitiated) {
            switch src {
            case .appleMusic:
                _ = Self.runAppleScript("tell application \"Music\" to set player position to \(clamped)")
            case .spotify:
                _ = Self.runAppleScript("tell application \"Spotify\" to set player position to \(clamped)")
            case .cider:
                await Self.sendCiderSeek(seconds: clamped, token: token)
            default:
                break
            }
        }
    }

    public func toggleFavorite() {
        guard state.hasTrack else { return }
        state.isFavorited.toggle()
        let nextFav = state.isFavorited
        let src = state.source
        let token = ciderAPIToken

        Task.detached(priority: .userInitiated) {
            switch src {
            case .appleMusic:
                _ = Self.runAppleScript("tell application \"Music\" to set favorited of current track to \(nextFav ? "true" : "false")")
            case .spotify:
                let value = nextFav ? "true" : "false"
                _ = Self.runAppleScript("tell application \"Spotify\" to set starred of current track to \(value)")
            case .cider:
                await Self.sendCiderCommand(path: "/api/v1/playback/add-to-library", token: token)
            default:
                break
            }
        }
    }

    public func launchAppleMusic() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    public func refreshAirPlayRoutes() {
        guard !isDemo else {
            airPlayRoutes = [
                AirPlayRouteItem(id: "mac", name: "MacBook Pro Speakers", isSelected: true, kindSymbol: "laptopcomputer"),
                AirPlayRouteItem(id: "homepod", name: "Studio HomePod", isSelected: false, kindSymbol: "homepodmini.fill")
            ]
            return
        }
        Task.detached(priority: .utility) {
            let script = """
            tell application "Music"
                if not running then return ""
                set out to ""
                try
                    repeat with d in (get AirPlay devices)
                        set out to out & (name of d) & "::" & ((selected of d) as string) & "||"
                    end repeat
                end try
                return out
            end tell
            """
            let raw = Self.runAppleScript(script)?.stringValue ?? ""
            var parsed: [AirPlayRouteItem] = []
            for entry in raw.components(separatedBy: "||") where !entry.isEmpty {
                let cols = entry.components(separatedBy: "::")
                if cols.count == 2 {
                    let name = cols[0]
                    let selected = cols[1].lowercased() == "true"
                    let sym = name.localizedCaseInsensitiveContains("HomePod") ? "homepodmini.fill" : (name.localizedCaseInsensitiveContains("Mac") ? "laptopcomputer" : "airplayaudio")
                    parsed.append(AirPlayRouteItem(id: name, name: name, isSelected: selected, kindSymbol: sym))
                }
            }
            let routesSnapshot = parsed
            await MainActor.run {
                self.airPlayRoutes = routesSnapshot
            }
        }
    }

    public func selectAirPlayRoute(_ route: AirPlayRouteItem) {
        guard !isDemo else {
            airPlayRoutes = airPlayRoutes.map {
                AirPlayRouteItem(id: $0.id, name: $0.name, isSelected: $0.id == route.id ? !$0.isSelected : $0.isSelected, kindSymbol: $0.kindSymbol)
            }
            return
        }
        let escaped = route.name.replacingOccurrences(of: "\"", with: "\\\"")
        let nextSel = !route.isSelected
        Task.detached(priority: .userInitiated) {
            _ = Self.runAppleScript("""
            tell application "Music"
                try
                    set selected of (first AirPlay device whose name is "\(escaped)") to \(nextSel ? "true" : "false")
                end try
            end tell
            """)
            await MainActor.run {
                self.refreshAirPlayRoutes()
            }
        }
    }

    private func sendCommand(action: String) {
        let runningBundles = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let resolvedSource: MediaPlayerSource = {
            if state.source != .none { return state.source }
            if runningBundles.contains("com.apple.Music") { return .appleMusic }
            if runningBundles.contains("com.spotify.client") { return .spotify }
            return .none
        }()

        if action == "playpause" {
            state.isPlaying.toggle()
        }

        let token = ciderAPIToken
        Task.detached(priority: .userInitiated) {
            switch resolvedSource {
            case .appleMusic:
                _ = Self.runAppleScript("tell application \"Music\" to \(action)")
            case .spotify:
                _ = Self.runAppleScript("tell application \"Spotify\" to \(action)")
            case .cider:
                let path: String
                switch action {
                case "playpause": path = "/api/v1/playback/playpause"
                case "next track": path = "/api/v1/playback/next"
                default: path = "/api/v1/playback/previous"
                }
                await Self.sendCiderCommand(path: path, token: token)
            case .neteaseMusic, .qqMusic, .tidal, .youtubeMusic, .amazonMusic:
                let keyCode: Int32
                switch action {
                case "playpause": keyCode = 16 // NX_KEYTYPE_PLAY
                case "next track": keyCode = 17 // NX_KEYTYPE_NEXT
                default: keyCode = 18 // NX_KEYTYPE_PREVIOUS
                }
                Self.postMediaKey(keyCode)
            case .none:
                break
            }
            try? await Task.sleep(nanoseconds: 180_000_000)
            await MainActor.run {
                self.refresh()
            }
        }
    }

    // MARK: - Multi-Source Querying

    nonisolated private static func fetchPlaybackState(
        preference: MediaSourcePreference,
        runningBundles: Set<String>,
        ciderToken: String,
        cachedTrackKey: String,
        cachedArtwork: Data?,
        cachedEmbeddedLyrics: String?
    ) async -> MediaPlaybackState {
        let order: [MediaPlayerSource]
        switch preference {
        case .auto:
            order = [.appleMusic, .spotify, .cider, .neteaseMusic, .qqMusic, .tidal, .youtubeMusic, .amazonMusic]
        case .appleMusic: order = [.appleMusic]
        case .spotify: order = [.spotify]
        case .neteaseMusic: order = [.neteaseMusic]
        case .qqMusic: order = [.qqMusic]
        case .tidal: order = [.tidal]
        case .youtubeMusic: order = [.youtubeMusic]
        case .amazonMusic: order = [.amazonMusic]
        case .cider: order = [.cider]
        }

        for src in order {
            guard src.bundleIdentifiers.contains(where: { runningBundles.contains($0) }) else { continue }
            switch src {
            case .appleMusic:
                if let m = queryAppleMusic(cachedTrackKey: cachedTrackKey, cachedArtwork: cachedArtwork, cachedLyrics: cachedEmbeddedLyrics) {
                    if m.isPlaying || preference != .auto { return m }
                    return m
                }
            case .spotify:
                if let s = querySpotify() { return s }
            case .cider:
                if let c = await queryCider(token: ciderToken) { return c }
            case .neteaseMusic, .qqMusic, .tidal, .youtubeMusic, .amazonMusic:
                if let w = queryWindowTitlePlayer(source: src) { return w }
            case .none:
                break
            }
        }
        return MediaPlaybackState()
    }

    nonisolated private static func queryAppleMusic(
        cachedTrackKey: String,
        cachedArtwork: Data?,
        cachedLyrics: String?
    ) -> MediaPlaybackState? {
        let script = """
        tell application "Music"
            set pState to (player state as string)
            if pState is "stopped" then return "STOPPED"
            try
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to duration of current track
                set tPos to player position
                set tFav to false
                try
                    set tFav to favorited of current track
                end try
                return pState & "||" & tName & "||" & tArtist & "||" & tAlbum & "||" & (tDur as string) & "||" & (tPos as string) & "||" & (tFav as string)
            on error
                return "STOPPED"
            end try
        end tell
        """
        guard let output = runAppleScript(script)?.stringValue, output != "STOPPED" else {
            return nil
        }
        let parts = output.components(separatedBy: "||")
        guard parts.count >= 6 else { return nil }

        let title = parts[1]
        let artist = parts[2]
        let album = parts[3]
        let duration = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let elapsed = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0
        let isFav = parts.count >= 7 ? (parts[6].lowercased() == "true") : false
        let isPlaying = parts[0].lowercased() == "playing"
        let key = "\(MediaPlayerSource.appleMusic.rawValue)|\(title)|\(artist)|\(album)"

        let artwork: Data?
        let lyrics: String?
        if key == cachedTrackKey {
            artwork = cachedArtwork
            lyrics = cachedLyrics
        } else {
            artwork = fetchAppleMusicArtworkData()
            lyrics = fetchAppleMusicLyrics()
        }

        return MediaPlaybackState(
            source: .appleMusic,
            isPlaying: isPlaying,
            title: title,
            artist: artist,
            album: album,
            elapsedSeconds: elapsed,
            durationSeconds: duration,
            isFavorited: isFav,
            artworkData: artwork,
            embeddedLyrics: lyrics
        )
    }

    nonisolated private static func fetchAppleMusicArtworkData() -> Data? {
        let script = """
        tell application "Music"
            try
                return raw data of artwork 1 of current track
            on error
                return ""
            end try
        end tell
        """
        guard let descriptor = runAppleScript(script) else { return nil }
        let data = descriptor.data
        return data.isEmpty ? nil : data
    }

    nonisolated private static func fetchAppleMusicLyrics() -> String? {
        let script = """
        tell application "Music"
            try
                return lyrics of current track
            on error
                return ""
            end try
        end tell
        """
        if let text = runAppleScript(script)?.stringValue, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text
        }
        // Fallback: inspect local file ID3/MP4 embedded lyrics tag via AVAsset when track is on disk.
        let pathScript = """
        tell application "Music"
            try
                set loc to location of current track
                return POSIX path of loc
            on error
                return ""
            end try
        end tell
        """
        if let posix = runAppleScript(pathScript)?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
           !posix.isEmpty,
           FileManager.default.fileExists(atPath: posix) {
            let asset = AVURLAsset(url: URL(fileURLWithPath: posix))
            if let assetLyrics = asset.lyrics, !assetLyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return assetLyrics
            }
        }
        return nil
    }

    nonisolated private static func querySpotify() -> MediaPlaybackState? {
        let script = """
        tell application "Spotify"
            set pState to (player state as string)
            if pState is "stopped" then return "STOPPED"
            try
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to (duration of current track) / 1000.0
                set tPos to player position
                set tFav to false
                try
                    set tFav to starred of current track
                end try
                return pState & "||" & tName & "||" & tArtist & "||" & tAlbum & "||" & (tDur as string) & "||" & (tPos as string) & "||" & (tFav as string)
            on error
                return "STOPPED"
            end try
        end tell
        """
        guard let output = runAppleScript(script)?.stringValue, output != "STOPPED" else {
            return nil
        }
        let parts = output.components(separatedBy: "||")
        guard parts.count >= 6 else { return nil }
        return MediaPlaybackState(
            source: .spotify,
            isPlaying: parts[0].lowercased() == "playing",
            title: parts[1],
            artist: parts[2],
            album: parts[3],
            elapsedSeconds: Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0,
            durationSeconds: Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0,
            isFavorited: parts.count > 6 && parts[6].lowercased() == "true"
        )
    }

    nonisolated private static func queryWindowTitlePlayer(source: MediaPlayerSource) -> MediaPlaybackState? {
        guard let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        let pids = Set(NSWorkspace.shared.runningApplications
            .filter { app in source.bundleIdentifiers.contains(app.bundleIdentifier ?? "") }
            .map(\.processIdentifier))

        for win in list {
            guard let pid = win[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                  let titleRaw = win[kCGWindowName as String] as? String else {
                continue
            }
            let cleaned = titleRaw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty,
                  cleaned != source.rawValue,
                  cleaned.contains(" - ") || cleaned.contains(" — ") else {
                continue
            }

            let sep = cleaned.contains(" - ") ? " - " : " — "
            let parts = cleaned.components(separatedBy: sep)
            let songTitle = parts.first?.trimmingCharacters(in: .whitespaces) ?? cleaned
            let artist = parts.dropFirst().joined(separator: sep).trimmingCharacters(in: .whitespaces)
            return MediaPlaybackState(
                source: source,
                isPlaying: true,
                title: songTitle,
                artist: artist.isEmpty ? source.rawValue : artist
            )
        }
        return nil
    }

    nonisolated private static func queryCider(token: String) async -> MediaPlaybackState? {
        guard let url = URL(string: "http://127.0.0.1:10767/api/v1/playback/now-playing") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 1.5
        if !token.isEmpty {
            req.setValue(token, forHTTPHeaderField: "apptoken")
        }
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let info = json["info"] as? [String: Any] else {
            return nil
        }

        let title = (info["name"] as? String) ?? ""
        guard !title.isEmpty else { return nil }
        let artist = (info["artistName"] as? String) ?? ""
        let album = (info["albumName"] as? String) ?? ""
        let durationMs = (info["durationInMillis"] as? Double) ?? 0
        let elapsed = (info["currentPlaybackTime"] as? Double) ?? 0
        let isPlaying = (info["state"] as? String)?.lowercased() == "playing" || ((json["isPlaying"] as? Bool) ?? false)

        return MediaPlaybackState(
            source: .cider,
            isPlaying: isPlaying,
            title: title,
            artist: artist,
            album: album,
            elapsedSeconds: elapsed,
            durationSeconds: durationMs > 0 ? durationMs / 1000.0 : 0,
            isFavorited: (info["inFavorites"] as? Bool) ?? false
        )
    }

    nonisolated private static func sendCiderCommand(path: String, token: String) async {
        guard let url = URL(string: "http://127.0.0.1:10767\(path)") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 2.0
        if !token.isEmpty {
            req.setValue(token, forHTTPHeaderField: "apptoken")
        }
        _ = try? await URLSession.shared.data(for: req)
    }

    nonisolated private static func sendCiderSeek(seconds: Double, token: String) async {
        guard let url = URL(string: "http://127.0.0.1:10767/api/v1/playback/seek") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 2.0
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty {
            req.setValue(token, forHTTPHeaderField: "apptoken")
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["position": seconds])
        _ = try? await URLSession.shared.data(for: req)
    }

    nonisolated private static func postMediaKey(_ key: Int32) {
        func send(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0x0A00 : 0x0B00)
            let data1 = Int((Int(key) << 16) | (down ? 0x0A00 : 0x0B00))
            let ev = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            )
            ev?.cgEvent?.post(tap: .cghidEventTap)
        }
        send(down: true)
        send(down: false)
    }

    nonisolated private static func runAppleScript(_ source: String) -> NSAppleEventDescriptor? {
        var errorDict: NSDictionary?
        let script = NSAppleScript(source: source)
        return script?.executeAndReturnError(&errorDict)
    }
}
